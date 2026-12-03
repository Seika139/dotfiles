import json
import os
import re
import stat
import subprocess
import sys
from dataclasses import dataclass
from decimal import Decimal
from difflib import unified_diff
from pathlib import Path
from tempfile import mkdtemp


@dataclass(frozen=True)
class FileState:
    kind: str
    identity: tuple[int, int] | None = None
    destination: str | None = None
    directory_link: bool = False


def inspect(path: Path, *, follow_link: bool = True) -> FileState:
    try:
        entry = path.lstat()
    except (FileNotFoundError, NotADirectoryError):
        return FileState("missing")

    identity = (entry.st_dev, entry.st_ino)
    if stat.S_ISLNK(entry.st_mode):
        destination = os.readlink(path)
        directory_link = bool(getattr(entry, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_DIRECTORY)
        if not follow_link:
            return FileState("symlink", identity, destination, directory_link)
        try:
            referent = path.stat()
        except (FileNotFoundError, NotADirectoryError):
            return FileState("broken symlink", identity, destination)
        except OSError:
            return FileState("unresolvable symlink", identity, destination)
        kind = (
            "symlink"
            if stat.S_ISREG(referent.st_mode) and not is_reparse_point(referent)
            else "symlink to non-regular file"
        )
        return FileState(kind, identity, destination, directory_link)
    if stat.S_ISREG(entry.st_mode) and not is_reparse_point(entry):
        return FileState("regular file", identity)
    return FileState("non-regular file", identity)


def is_reparse_point(entry: os.stat_result) -> bool:
    return bool(getattr(entry, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT)


def directory_identity(path: Path) -> tuple[int, int]:
    entry = path.lstat()
    if not stat.S_ISDIR(entry.st_mode) or is_reparse_point(entry):
        raise ValueError(f"通常のディレクトリが必要です ({path})")
    return entry.st_dev, entry.st_ino


def json_object(data: bytes, path: Path) -> dict:
    def unique_keys(pairs: list[tuple[str, object]]) -> dict:
        result = {}
        for key, value in pairs:
            if key in result:
                raise ValueError(f"重複キー {key!r}")
            result[key] = value
        return result

    def reject_constant(value: str) -> None:
        raise ValueError(f"JSON で使えない値 {value}")

    def number(value: str) -> tuple[Decimal]:
        # 型を分けて JSON の true と数値の 1 が等しいと判定されるのを防ぐ。
        return (Decimal(value),)

    try:
        value = json.loads(
            data.decode("utf-8"),
            object_pairs_hook=unique_keys,
            parse_constant=reject_constant,
            parse_int=number,
            parse_float=number,
        )
        if not isinstance(value, dict):
            raise ValueError("JSON オブジェクトが必要です")
        return value
    except (ValueError, ArithmeticError, RecursionError) as error:
        raise ValueError(f"{path} の JSON が不正です ({error})") from error


def status_path(path: Path | str) -> str:
    native = str(path)
    if sys.platform != "win32" or native.startswith("\\\\.\\"):
        return native

    argument = native
    if argument.startswith("\\\\?\\"):
        argument = argument[4:]
        if argument[:4].upper() == "UNC\\":
            argument = "\\\\" + argument[4:]
        elif not re.match(r"[A-Za-z]:\\", argument):
            return native
    if argument.startswith(("\\\\", "//")):
        # UNC を cygpath に渡すと、到達できない共有の応答を待つことがある。
        return argument.replace("\\", "/")

    try:
        converted = subprocess.run(
            ["cygpath", "-u", "--", argument],
            capture_output=True,
            check=True,
            encoding="utf-8",
            env={**os.environ, "LC_ALL": "C.UTF-8"},
        ).stdout.removesuffix("\n")
    except (OSError, subprocess.CalledProcessError, UnicodeError):
        return native
    return converted or native


def show_status(source: Path, target: Path) -> None:
    paths = (source, target)
    states = tuple(inspect(path) for path in paths)
    for label, path, state in zip(("dotfiles", "Orca"), paths, states):
        destination = f" -> {status_path(state.destination)}" if state.destination is not None else ""
        print(f"{label}  {status_path(path)}  [{state.kind}]{destination}")

    if any(state.kind not in ("regular file", "symlink") for state in states):
        return
    contents = tuple(path.read_bytes() for path in paths)
    documents = tuple(json_object(data, path) for data, path in zip(contents, paths))
    if documents[0] == documents[1]:
        print("JSON の内容は同じです。")
        return

    try:
        formatted = tuple(
            subprocess.run(["jq", "-M", "-S", "."], input=data, capture_output=True, check=True).stdout
            for data in contents
        )
        if tuple(json_object(data, path) for data, path in zip(formatted, paths)) != documents:
            raise ValueError("整形後の JSON で値が変わりました")
    except FileNotFoundError as error:
        raise ValueError("差分表示には PATH 上の jq が必要です。") from error
    except (subprocess.CalledProcessError, ValueError):
        print("jq で値を保持して整形できないため、元ファイルの差分を表示します。")
        formatted = contents

    before, after = (data.decode("utf-8").removesuffix("\n").split("\n") for data in formatted)
    for line in unified_diff(before, after, str(source), str(target), lineterm=""):
        print(line)


def matches_snapshot(path: Path, state: FileState, data: bytes | None) -> bool:
    return inspect(path, follow_link=False) == state and (data is None or path.read_bytes() == data)


def links_to(path: Path, source: Path, state: FileState) -> bool:
    if state.kind != "symlink" or state.destination is None:
        return False
    destination = path.parent / state.destination
    return (
        inspect(destination, follow_link=False).kind == "regular file"
        and path.samefile(source)
        and str(path.resolve(strict=True)) == str(source.resolve(strict=True))
    )


def write_private_file(path: Path, data: bytes) -> None:
    flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_BINARY", 0)
    with os.fdopen(os.open(path, flags, 0o600), "wb") as output:
        output.write(data)


def install_keybindings(
    source: Path,
    target: Path,
    directories: tuple[tuple[int, int], ...],
    source_state: FileState,
    source_data: bytes,
    target_state: FileState,
    target_data: bytes | None,
) -> None:
    local = Path(target.name)
    workspace = Path(Path(mkdtemp(prefix=".keybindings-", dir=".")).name)
    backup = workspace / target.name
    replacement = workspace / "replacement"
    recovery = workspace / "recovery"
    discard_after_restore = False
    keep_backup = True
    published = False

    def check_directories() -> None:
        if (directory_identity(source.parent), directory_identity(target.parent)) != directories:
            raise ValueError("処理中に設定ディレクトリが移動しました。")

    try:
        if target_data is None:
            write_private_file(replacement, source_data)
        check_directories()
        local.rename(backup)
        # 相対リンクは退避先でたどらず、取り出したエントリとリンク文字列を照合する。
        if not matches_snapshot(backup, target_state, target_data) or not matches_snapshot(
            source, source_state, source_data
        ):
            raise ValueError("準備中に設定が変わりました。")
        check_directories()
        discard_after_restore = True
        if target_data is None:
            replacement_state = inspect(replacement, follow_link=False)
            os.link(replacement, local)
        else:
            local.symlink_to(source)
        published = True
        if target_data is None:
            installed = matches_snapshot(local, replacement_state, source_data)
        else:
            installed = links_to(local, source, inspect(local)) and local.read_bytes() == source_data
        if (
            not installed
            or not matches_snapshot(source, source_state, source_data)
            or not matches_snapshot(backup, target_state, target_data)
        ):
            raise ValueError("ファイルの状態または内容が変わりました")
        check_directories()
        keep_backup = False
    except (OSError, ValueError, KeyboardInterrupt) as error:
        if published:
            raise ValueError(f"設置後の確認に失敗しました ({error})。\n退避先: {Path.cwd() / backup}") from error
        saved = inspect(backup, follow_link=False)
        if saved.kind == "missing":
            raise
        backup_path = Path.cwd() / backup
        try:
            if saved.destination is not None:
                os.symlink(saved.destination, local, target_is_directory=saved.directory_link)
            elif saved.kind == "regular file":
                if discard_after_restore:
                    os.link(backup, local)
                else:
                    write_private_file(recovery, backup.read_bytes())
                    os.link(recovery, local)
            else:
                raise ValueError("退避したエントリを手動で確認してください。")
        except (OSError, ValueError) as restore_error:
            raise ValueError(
                f"{error}\n元の場所に復旧できませんでした ({restore_error})。\n退避先: {backup_path}"
            ) from error
        if not discard_after_restore:
            raise ValueError(f"{error}\n元の場所に復旧し、退避も保持しました。\n退避先: {backup_path}") from error
        keep_backup = False
        raise
    finally:
        try:
            replacement.unlink(missing_ok=True)
            recovery.unlink(missing_ok=True)
            if not keep_backup:
                backup.unlink(missing_ok=True)
            if not os.path.lexists(backup):
                workspace.rmdir()
        except OSError as error:
            raise ValueError(f"一時作業場所を片付けられませんでした ({Path.cwd() / workspace}): {error}") from error


def change_link(command: str, source: Path, target: Path) -> None:
    parents = (source.parent, target.parent)
    directories = tuple(directory_identity(path) for path in parents)
    if directories[0] == directories[1] and Path(source.name) == Path(target.name):
        raise ValueError("dotfiles 側と Orca 側には別々のパスが必要です。")
    source_state, target_state = inspect(source), inspect(target)
    if source_state.kind != "regular file":
        raise ValueError(f"dotfiles 側に通常ファイルが必要です ({source}, {source_state.kind})")

    linked = links_to(target, source, target_state)
    if not linked and target_state.kind != "regular file":
        raise ValueError(
            f"Orca 側を確認してください ({target}, {target_state.kind})。\n"
            "mise run orca-keybindings status で状態を表示できます。"
        )

    if command == "unsync" and not linked:
        print("両方とも通常ファイルです。")
        return

    source_data = source.read_bytes()
    target_data = None
    if command == "sync":
        source_json = json_object(source_data, source)
        if linked:
            print(f"適用済みです ({target})")
            return
        target_data = target.read_bytes()
        if source_json != json_object(target_data, target):
            raise ValueError("JSON の内容が異なります。mise run orca-keybindings status で確認してください。")

    previous_directory = Path.cwd()
    os.chdir(target.parent)
    try:
        # .orca が移動しても新しいディレクトリへ書き込まないよう、元の実体を固定する。
        if directory_identity(Path(".")) != directories[1]:
            raise ValueError("処理中に Orca の設定ディレクトリが移動しました。")
        install_keybindings(source, target, directories, source_state, source_data, target_state, target_data)
    finally:
        os.chdir(previous_directory)

    message = "リンクを作成しました" if command == "sync" else "通常ファイルに戻しました"
    print(f"{message} ({target})")


def main(command: str) -> None:
    source = Path(__file__).resolve().parents[2] / "keybindings.json"
    target = Path.home() / ".orca" / "keybindings.json"
    if command == "status":
        show_status(source, target)
    elif command in ("sync", "unsync"):
        change_link(command, source, target)
    else:
        raise ValueError("mise run orca-keybindings --help で使い方を確認してください。")


if __name__ == "__main__":
    try:
        main(sys.argv[1] if len(sys.argv) == 2 else "")
    except (OSError, ValueError) as error:
        print(error, file=sys.stderr)
        sys.exit(1)
