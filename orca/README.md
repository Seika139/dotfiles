# Sync Orca Settings

Orca デスクトップのカスタムショートカットを `keybindings.json` に保存します。
反映先は各マシンの `~/.orca/keybindings.json` です。 [Orca Settings reference](https://orca.dev/docs/settings#shortcuts)

初期値には Windows のカスタム設定を `platforms.win32` に収録しています。
macOS と Linux はそれぞれ `platforms.darwin` と `platforms.linux` の自分用の割り当てを追加するまで、Orca の既定のショートカットを使います。
全 OS に追加する場合は `keybindings` に指定できます。
`Mod` は macOS で Command、Windows と Linux で Ctrl です。
追加する割り当ては対象 OS で既定やアプリの操作と競合しないことを確認してください。 [Orca の割り当て読み込み](https://github.com/stablyai/orca/blob/v1.4.287/src/main/keybindings/keybinding-file.ts)、[修飾キーの表示](https://github.com/stablyai/orca/blob/v1.4.287/src/shared/keybindings/formatting.ts)

## 同期・解除・確認

dotfiles のルートから `orca/` に移動して実行します。
Python 3.10 以降を `python` または `python3` として利用できるようにし、差分表示に使う [jq](https://jqlang.org/download/) を用意してください。
`jq --version` で PATH から起動できることを確認できます。
Windows 版 Orca の設定を扱うときは、Git Bash の `bash` が PATH にある Windows 側の PowerShell で実行します。
mise に設定ファイルの承認を求められた場合は、`orca/` 内で `mise trust mise.toml` を実行します。
macOS や Linux でタスクが一覧に出ない場合は、`orca/` 内で `chmod +x mise/tasks/orca-keybindings.sh` を実行します。

`status` は Orca の起動中も実行できます。
`sync` と `unsync` の前には Orca アプリを完全に終了し、Orca の外のターミナルから、両方のファイルをエディターなどが保存していない間に実行してください。

引数を省略して `mise run orca-keybindings` を実行すると、`fzf` で `status`、`sync`、`unsync` の順に表示されます。
対話選択には端末と PATH 上の `fzf` が必要です。Esc でキャンセルすると処理を実行せずに終了します。
サブコマンドを直接指定する場合は `fzf` は不要です。

```bash
cd orca
mise run orca-keybindings status
mise run orca-keybindings sync
mise run orca-keybindings unsync
```

dotfiles のルートから直接実行する場合は、`mise -C orca run orca-keybindings status` のように指定できます。
ルートのロックファイルを読めない WSL の mise でも、Python と jq が PATH から利用できれば、`orca/` 内で `mise run --skip-tools orca-keybindings status` のように依存ツールの自動導入を省略できます。

- `status` は両方のファイルの種類とリンク先を表示します。JSON の内容が異なるときは `jq` でキーを整列して差分を表示します。数値の丸めなどで `jq` の整形後に値が変わる場合は、元ファイルの差分を表示します。
- `sync` は、両方の通常ファイルが同じ JSON オブジェクトのときに `~/.orca/keybindings.json` をシンボリックリンクに置き換えます。リンク先は実行したタスクがあるチェックアウトの `orca/keybindings.json` の絶対パスです。整形やキー順の違いは無視し、重複キーはエラーにします。内容が異なる場合は、`status` を見て残す割り当てを両方に反映してから再実行してください。
- `unsync` は dotfiles 側へのリンクを、その時点の内容を持つ独立した通常ファイルに戻します。すでに両方が通常ファイルなら、そのまま終了します。

Windows でシンボリックリンクの作成権限がない場合、`sync` は元ファイルを保持してエラーで終了します。
必要に応じて Windows の開発者モードを有効にしてください。

`sync` と `unsync` は、Orca 側の元のファイルまたはリンクを `.orca/.keybindings-…/keybindings.json` に一時退避してから検証し、空いているときにだけ元のパスへ設置します。
同時変更の検出範囲は設置後の最終確認までです。その後、アプリやエディターが独自に保存した変更は検証の対象外です。
検証や復旧に失敗して退避が残った場合は、エラーに退避先が表示されます。
Orca を終了した状態で `status` を実行してください。現在の設定があれば別名で保管し、退避先と比較して残す割り当てを反映してください。
退避がリンクの場合は参照先の現在の内容を確認してください。相対パスは元の `.orca/` を基準に解決します。

Orca v1.4.287 の設定画面で保存すると、一時ファイルで `keybindings.json` が置き換わるため、シンボリックリンクが通常ファイルに戻ることがあります。
画面から保存した後は `status` で確認できます。 [Orca のファイル保存処理](https://github.com/stablyai/orca/blob/v1.4.287/src/main/keybindings/keybinding-file-parser.ts)

ファイルを編集した後に Orca へ反映するには、「Settings」→「Keyboard shortcuts」でキーバインドファイルのメニューから「Reload from disk」を選択します。 [Orca の再読み込みメニュー](https://github.com/stablyai/orca/blob/v1.4.287/src/renderer/src/components/settings/shortcuts/KeybindingsFileActions.tsx)

## 一般設定

テーマなどの一般設定は各端末の Orca の画面で設定します。
Orca 1.4.287 の CLI ヘルプに設定同期コマンドはなく、一般設定ファイルとペア間同期の対応は開発中です。
dotfiles へ保存するのはショートカットだけです。 [一般設定ファイルの PR](https://github.com/stablyai/orca/pull/43604)、[ペア間同期の PR](https://github.com/stablyai/orca/pull/41627)
