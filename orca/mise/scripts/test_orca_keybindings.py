import os
import shutil
import subprocess
import unittest
from contextlib import contextmanager, redirect_stdout
from io import StringIO
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

from orca_keybindings import change_link, show_status, status_path


class OrcaKeybindingsTest(unittest.TestCase):
    def setUp(self):
        sandbox = TemporaryDirectory()
        self.addCleanup(sandbox.cleanup)
        root = Path(sandbox.name)
        self.source = root / "dotfiles" / "keybindings.json"
        self.target = root / ".orca" / "keybindings.json"
        for path in (self.source, self.target):
            path.parent.mkdir()
            path.write_bytes(b'{"b":[1, true],"a":"old"}\n')

    def change(self, command):
        with redirect_stdout(StringIO()) as output:
            change_link(command, self.source, self.target)
        return output.getvalue()

    def status(self):
        with redirect_stdout(StringIO()) as output:
            show_status(self.source, self.target)
        return output.getvalue()

    def require_symlink(self):
        probe = self.target.with_suffix(".probe")
        try:
            probe.symlink_to(self.source)
        except OSError as error:
            if getattr(error, "winerror", None) == 1314:
                self.skipTest("Windows のシンボリックリンク作成権限がありません")
            raise
        probe.unlink()

    def test_sync_and_unsync_are_idempotent(self):
        self.require_symlink()
        self.target.write_bytes(b'{ "a":"old",\n"b":[1.0,true] }')
        self.assertIn("内容は同じ", self.status())
        self.change("sync")
        self.assertTrue(self.target.is_symlink())
        self.assertEqual(self.target.resolve(), self.source.resolve())
        self.assertIn("適用済み", self.change("sync"))
        self.assertIn("symlink] ->", self.status())
        self.source.write_bytes(b'{"a":"current"}\n')
        self.change("unsync")
        self.assertFalse(self.target.is_symlink())
        self.assertEqual(self.target.read_bytes(), self.source.read_bytes())
        self.assertFalse(self.target.samefile(self.source))
        self.target.write_bytes(b"independent")
        self.assertIn("通常ファイル", self.change("unsync"))
        self.assertEqual(self.target.read_bytes(), b"independent")
        self.assertEqual(self.source.read_bytes(), b'{"a":"current"}\n')

    def test_status_converts_windows_file_paths_and_link_destination(self):
        self.require_symlink()
        self.target.unlink()
        self.target.symlink_to(self.source)
        display = {self.source: "/source", self.target: "/target", os.readlink(self.target): "/destination"}
        with patch("orca_keybindings.status_path", side_effect=display.__getitem__):
            output = self.status()
        self.assertIn("dotfiles  /source  [regular file]", output)
        self.assertIn("Orca  /target  [symlink] -> /destination", output)
        self.assertIn("内容は同じ", output)

    def test_status_path_passes_windows_paths_to_cygpath(self):
        examples = (
            (r"\\?\C:\space dir\日本語.json", r"C:\space dir\日本語.json", "/c/space dir/日本語.json"),
            (r"..\relative dir\file.json", r"..\relative dir\file.json", "../relative dir/file.json"),
        )
        with patch("orca_keybindings.sys.platform", "win32"), patch("orca_keybindings.subprocess.run") as cygpath:
            for native, argument, converted in examples:
                with self.subTest(native=native):
                    cygpath.return_value.stdout = converted + "\n"
                    self.assertEqual(status_path(native), converted)
                    self.assertEqual(cygpath.call_args.args, (["cygpath", "-u", "--", argument],))

    def test_status_path_displays_unc_without_cygpath(self):
        expected = "//server/share/space dir/日本語.json"
        examples = (r"\\server\share\space dir\日本語.json", r"\\?\unc\server\share\space dir\日本語.json", expected)
        with patch("orca_keybindings.sys.platform", "win32"), patch("orca_keybindings.subprocess.run") as cygpath:
            for native in examples:
                with self.subTest(native=native):
                    self.assertEqual(status_path(native), expected)
            cygpath.assert_not_called()

    def test_status_path_preserves_native_path_when_conversion_fails(self):
        native = r"\\?\C:\folder\file.json"
        with patch("orca_keybindings.sys.platform", "win32"), patch("orca_keybindings.subprocess.run") as cygpath:
            unsupported = r"\\?\Volume{guid}\file.json"
            self.assertEqual(status_path(unsupported), unsupported)
            cygpath.assert_not_called()
            for error in (FileNotFoundError(), subprocess.CalledProcessError(1, "cygpath")):
                with self.subTest(error=error):
                    cygpath.side_effect = error
                    self.assertEqual(status_path(native), native)

    @unittest.skipUnless(shutil.which("jq"), "jq がありません")
    def test_status_shows_sorted_json_diff_without_writing(self):
        target_data = b'{"a":"new","b":[1,true]}\n'
        self.target.write_bytes(target_data)
        with self.assertRaisesRegex(ValueError, "status"):
            self.change("sync")
        output = self.status()
        self.assertEqual(output.count("[regular file]"), 2)
        self.assertIn(f"--- {self.source}\n+++ {self.target}\n", output)
        self.assertIn('-  "a": "old",', output)
        self.assertIn('+  "a": "new",', output)
        self.assertNotIn('+  "b"', output)
        self.assertEqual(self.target.read_bytes(), target_data)

    def test_status_preserves_diff_if_jq_loses_precision(self):
        self.source.write_bytes(b'{"a":9007199254740992}')
        self.target.write_bytes(b'{"a":9007199254740993}')
        rounded = b'{\n  "a": 9007199254740992\n}\n'
        with patch("orca_keybindings.status_path", side_effect=str), patch("orca_keybindings.subprocess.run") as jq:
            jq.return_value.stdout = rounded
            output = self.status()
        self.assertIn("元ファイルの差分", output)
        self.assertIn('+{"a":9007199254740993}', output)

    @unittest.skipUnless(shutil.which("jq"), "jq がありません")
    def test_status_diff_keeps_non_lf_unicode_separators(self):
        self.source.write_bytes('{"a":"x\u0085y"}'.encode())
        self.target.write_bytes('{"a":"x\u2028y"}'.encode())
        output = self.status()
        self.assertIn('-  "a": "x\u0085y"', output)
        self.assertIn('+  "a": "x\u2028y"', output)

    def test_invalid_or_different_json_preserves_files(self):
        source_data = self.source.read_bytes()
        examples = (
            (b'{"b":[true,true],"a":"old"}', "内容が異なります"),
            (br'{"outer":{"x":1,"\u0078":2}}', "重複キー"),
            (b'{"x":NaN}', "JSON が不正"),
            (b"{} {}", "JSON が不正"),
            (b"[]", "JSON オブジェクト"),
        )
        for data, message in examples:
            with self.subTest(message=message):
                self.target.write_bytes(data)
                with self.assertRaisesRegex(ValueError, message):
                    self.change("sync")
                self.assertEqual(self.target.read_bytes(), data)
                self.assertEqual(self.source.read_bytes(), source_data)

    def test_missing_and_non_regular_settings_are_preserved(self):
        self.target.unlink()
        self.assertIn("[missing]", self.status())
        for command in ("sync", "unsync"):
            with self.assertRaisesRegex(ValueError, "missing"):
                self.change(command)
        self.assertFalse(self.target.exists())
        self.target.mkdir()
        self.assertIn("[non-regular file]", self.status())
        for command in ("sync", "unsync"):
            with self.assertRaisesRegex(ValueError, "non-regular file"):
                self.change(command)
        self.assertTrue(self.target.is_dir())

    def test_foreign_and_broken_links_are_preserved(self):
        self.require_symlink()
        other = self.target.with_suffix(".other")
        self.target.unlink()
        self.target.symlink_to(other)
        for expected in ("broken symlink", "symlink"):
            self.assertIn(f"[{expected}] ->", self.status())
            for command in ("sync", "unsync"):
                with self.assertRaisesRegex(ValueError, expected):
                    self.change(command)
            self.assertEqual(self.target.readlink().name, other.name)
            other.write_bytes(self.source.read_bytes())

    def test_relative_symlink_to_source_is_recognized(self):
        self.require_symlink()
        self.target.unlink()
        self.target.symlink_to(os.path.relpath(self.source, self.target.parent))
        self.assertIn("適用済み", self.change("sync"))
        self.change("unsync")
        self.assertFalse(self.target.is_symlink())
        self.assertEqual(self.target.read_bytes(), self.source.read_bytes())

    def test_link_to_case_distinct_file_is_rejected(self):
        self.require_symlink()
        other = self.source.with_name("KEYBINDINGS.JSON")
        try:
            with other.open("xb") as output:
                output.write(self.source.read_bytes())
        except FileExistsError:
            self.skipTest("一時領域のファイル名は大文字と小文字を区別しません")
        self.target.unlink()
        self.target.symlink_to(other)
        for command in ("sync", "unsync"):
            with self.subTest(command=command):
                with self.assertRaisesRegex(ValueError, "symlink"):
                    self.change(command)
                self.assertTrue(self.target.is_symlink())
                self.assertTrue(self.target.samefile(other))
        self.assertFalse(self.target.samefile(self.source))

    def test_repository_symlink_is_preserved(self):
        self.require_symlink()
        data = self.source.read_bytes()
        other = self.source.rename(self.source.with_suffix(".other"))
        self.source.symlink_to(other)
        for command in ("sync", "unsync"):
            with self.assertRaisesRegex(ValueError, "dotfiles"):
                self.change(command)
        self.assertTrue(self.source.is_symlink())
        self.assertEqual(other.read_bytes(), data)
        self.assertEqual(self.target.read_bytes(), data)

    def test_link_creation_failure_preserves_target(self):
        data = self.target.read_bytes()
        with (
            patch.object(Path, "symlink_to", side_effect=PermissionError("symlink denied")),
            self.assertRaisesRegex(PermissionError, "symlink denied"),
        ):
            self.change("sync")
        self.assertEqual(self.target.read_bytes(), data)
        self.assertEqual(list(self.target.parent.iterdir()), [self.target])

    def test_rename_failure_preserves_target(self):
        data = self.target.read_bytes()
        with (
            patch.object(Path, "rename", side_effect=PermissionError("rename denied")),
            self.assertRaisesRegex(PermissionError, "rename denied"),
        ):
            self.change("sync")
        self.assertEqual(self.target.read_bytes(), data)
        self.assertEqual(list(self.target.parent.iterdir()), [self.target])

    def test_copy_failure_preserves_link(self):
        self.require_symlink()
        self.change("sync")
        original_fdopen = os.fdopen

        @contextmanager
        def fail_write(fd, mode):
            with (
                original_fdopen(fd, mode) as output,
                patch.object(output, "write", side_effect=OSError("copy failed")),
            ):
                yield output

        with (
            patch("orca_keybindings.os.fdopen", fail_write),
            self.assertRaisesRegex(OSError, "copy failed"),
        ):
            self.change("unsync")
        self.assertTrue(self.target.is_symlink())
        self.assertEqual(list(self.target.parent.iterdir()), [self.target])

    def backup(self):
        (backup,) = self.target.parent.glob(".keybindings-*/keybindings.json")
        return backup

    def atomic_save(self, path, data):
        saved = path.with_suffix(".saved")
        saved.write_bytes(data)
        saved.replace(path)

    def test_save_just_before_backup_is_preserved_for_sync(self):
        self.check_save_just_before_backup("sync")

    def test_save_just_before_backup_is_preserved_for_unsync(self):
        self.require_symlink()
        self.change("sync")
        self.check_save_just_before_backup("unsync")

    def check_save_just_before_backup(self, command):
        rename = Path.rename
        new_data = b'{"a":"new"}'

        def save_then_rename(path, backup):
            self.atomic_save(self.target, new_data)
            return rename(path, backup)

        with (
            patch.object(Path, "rename", save_then_rename),
            self.assertRaisesRegex(ValueError, "準備中に設定が変わりました") as error,
        ):
            self.change(command)
        backup = self.backup()
        self.assertIn(str(backup), str(error.exception))
        self.assertFalse(self.target.is_symlink())
        self.assertEqual(self.target.read_bytes(), new_data)
        self.assertEqual(backup.read_bytes(), new_data)
        self.assertFalse(backup.samefile(self.target))

    def test_save_just_before_installation_is_preserved_for_sync(self):
        create_link = Path.symlink_to
        original = self.target.read_bytes()

        def save_then_link(path, source):
            self.target.write_bytes(b'{"a":"new"}')
            return create_link(path, source)

        with (
            patch.object(Path, "symlink_to", save_then_link),
            self.assertRaisesRegex(ValueError, "退避先") as error,
        ):
            self.change("sync")
        self.assertFalse(self.target.is_symlink())
        self.assertEqual(self.target.read_bytes(), b'{"a":"new"}')
        backup = self.backup()
        self.assertIn(str(backup), str(error.exception))
        self.assertEqual(backup.read_bytes(), original)

    def test_save_just_before_installation_is_preserved_for_unsync(self):
        self.require_symlink()
        self.target.unlink()
        self.target.symlink_to(os.path.relpath(self.source, self.target.parent))
        destination = os.readlink(self.target)
        link = os.link

        def save_then_link(source, target):
            self.target.write_bytes(b'{"a":"new"}')
            return link(source, target)

        with (
            patch("orca_keybindings.os.link", save_then_link),
            self.assertRaisesRegex(ValueError, "退避先") as error,
        ):
            self.change("unsync")
        self.assertFalse(self.target.is_symlink())
        self.assertEqual(self.target.read_bytes(), b'{"a":"new"}')
        backup = self.backup()
        self.assertIn(str(backup), str(error.exception))
        self.assertEqual(os.readlink(backup), destination)

    def test_repository_save_during_sync_retains_original_backup(self):
        self.require_symlink()
        original = self.target.read_bytes()
        new_data = b'{"a":"new repository value"}'
        create_link = Path.symlink_to

        def save_then_link(path, source):
            self.atomic_save(self.source, new_data)
            create_link(path, source)

        with (
            patch.object(Path, "symlink_to", save_then_link),
            self.assertRaisesRegex(ValueError, "設置後の確認") as error,
        ):
            self.change("sync")
        self.assertTrue(self.target.is_symlink())
        self.assertEqual(self.target.read_bytes(), new_data)
        backup = self.backup()
        self.assertIn(str(backup), str(error.exception))
        self.assertEqual(backup.read_bytes(), original)

    @unittest.skipIf(os.name == "nt", "Windows では開いている通常ファイルを移動できない場合があります")
    def test_write_through_open_file_after_backup_is_retained(self):
        self.require_symlink()
        original = self.source.read_bytes()
        new_data = b'{"a":"edited through open descriptor"}'
        create_link = Path.symlink_to

        with self.target.open("r+b") as writer:
            def link_then_write(path, source):
                create_link(path, source)
                writer.write(new_data)
                writer.truncate()
                writer.flush()

            with (
                patch.object(Path, "symlink_to", link_then_write),
                self.assertRaisesRegex(ValueError, "設置後の確認") as error,
            ):
                self.change("sync")
        self.assertTrue(self.target.is_symlink())
        self.assertEqual(self.target.read_bytes(), original)
        backup = self.backup()
        self.assertIn(str(backup), str(error.exception))
        self.assertEqual(backup.read_bytes(), new_data)

    def test_orca_save_after_sync_installation_is_preserved(self):
        self.require_symlink()
        original = self.target.read_bytes()
        new_data = b'{"a":"saved by Orca"}'
        create_link = Path.symlink_to

        def link_then_save(path, source):
            create_link(path, source)
            self.atomic_save(self.target, new_data)

        with (
            patch.object(Path, "symlink_to", link_then_save),
            self.assertRaisesRegex(ValueError, "設置後の確認") as error,
        ):
            self.change("sync")
        self.assertFalse(self.target.is_symlink())
        self.assertEqual(self.target.read_bytes(), new_data)
        backup = self.backup()
        self.assertIn(str(backup), str(error.exception))
        self.assertEqual(backup.read_bytes(), original)

    def test_orca_save_after_unsync_installation_preserves_backup_link(self):
        self.require_symlink()
        self.change("sync")
        destination = os.readlink(self.target)
        data = self.source.read_bytes()
        link = os.link

        def link_then_save(source, target):
            link(source, target)
            self.atomic_save(self.target, data)

        with (
            patch("orca_keybindings.os.link", side_effect=link_then_save) as hardlink,
            self.assertRaisesRegex(ValueError, "設置後の確認") as error,
        ):
            self.change("unsync")
        self.assertEqual(hardlink.call_count, 1)
        self.assertFalse(self.target.is_symlink())
        self.assertEqual(self.target.read_bytes(), data)
        backup = self.backup()
        self.assertIn(str(backup), str(error.exception))
        self.assertEqual(os.readlink(backup), destination)

    def test_install_failure_restores_relative_symlink(self):
        self.require_symlink()
        self.target.unlink()
        self.target.symlink_to(os.path.relpath(self.source, self.target.parent))
        destination = os.readlink(self.target)
        with (
            patch("orca_keybindings.os.link", side_effect=PermissionError("installation denied")),
            self.assertRaisesRegex(PermissionError, "installation denied"),
        ):
            self.change("unsync")
        self.assertEqual(os.readlink(self.target), destination)
        self.assertTrue(self.target.samefile(self.source))
        self.assertEqual(list(self.target.parent.iterdir()), [self.target])

    def test_moved_configuration_directory_does_not_redirect_write(self):
        original = self.target.read_bytes()
        moved = self.target.parent.with_name(".orca-moved")
        rename = Path.rename

        def move_then_rename(path, backup):
            rename(self.target.parent, moved)
            self.target.parent.mkdir()
            self.target.write_bytes(b'{"a":"new"}')
            return rename(path, backup)

        cwd = Path.cwd()
        with (
            patch.object(Path, "rename", move_then_rename),
            self.assertRaises((ValueError, PermissionError)) as error,
        ):
            self.change("sync")
        self.assertEqual(Path.cwd(), cwd)
        if isinstance(error.exception, PermissionError):
            self.assertIn(getattr(error.exception, "winerror", None), (5, 32))
            self.assertFalse(moved.exists())
            self.assertEqual(self.target.read_bytes(), original)
            self.assertEqual(list(self.target.parent.iterdir()), [self.target])
            return
        self.assertIn("設定ディレクトリが移動", str(error.exception))
        self.assertEqual(self.target.read_bytes(), b'{"a":"new"}')
        (backup,) = moved.glob(".keybindings-*/keybindings.json")
        self.assertIn(str(backup), str(error.exception))
        self.assertEqual(backup.read_bytes(), original)
        self.assertEqual((moved / self.target.name).read_bytes(), original)


if __name__ == "__main__":
    unittest.main()
