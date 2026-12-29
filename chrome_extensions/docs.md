# Chrome のメディアコントロールから、再生中の動画・音声を再生・停止する拡張機能

## 拡張機能の作成

`manifest.json` と `background.js` を作成する。

## 拡張機能のインストール方法

1. Chrome の拡張機能管理ページ（chrome://extensions/）にアクセスする。
2. 右上の「デベロッパーモード」をオンにする。
3. 「パッケージ化されていない拡張機能を読み込む」をクリックし、`manifest.json` と `background.js` が含まれるフォルダを選択する。

## デバッグ

1. 拡張機能管理ページで、拡張機能の「Service Worker」を開く。
2. コンソールにエラーメッセージが表示されていないか確認する。
3. ショートカットキーを押して、コンソールにログが出力されるか確認する。

## 作成した拡張機能一覧

### Media Control Shortcut

`Ctrl+Shift+P` のショートカットキーを押すことで、Chrome 内のすべてのタブで再生中のメディアを一時停止・再生できるようになる。
Chrome の [キーボードショートカット設定](chrome://extensions/shortcuts) で「Chrome のみ」ではなく「グローバル」にすると、Chrome 以外のアプリを操作しているときでも実行できる。

#### Cannot access contents of url に対処

下記のようなエラーが出るときは `manifest.json` にその URL を追加する。

```txt
Uncaught (in promise) Error: Cannot access contents of url "https://...". Extension manifest must request permission to access this host.
```

### URL Incrementer

`Ctrl + Shift + ↑/↓` で URL 文字列を後ろから順にスラッシュ区切りで走査したときに、数字のみまたは `数字.拡張子` になっている箇所をインクリメント / デクリメントさせる。

### Ad Nuisance Remover

邪魔な全画面広告や対応済みの画面端固定広告を、拡張機能のアイコンクリックで現在のタブだけ非表示にし、広告によるスクロールなどの操作制限を解除する。
もう一度クリックすると、この拡張機能が行った非表示化とスクロール設定の変更を復元できる。
デバッグ時は `chrome://extensions/` でこの拡張機能の「Service Worker」を開き、実行できないページでの警告を確認する。

### YList Hotkeys

[YouTube Play List Friends](https://www.tanukistar.com/ylist/) を、他のアプリを操作しているときでもショートカットキーで操作できる。
タブを開いていないときは、キーを押すと自動で開く。
開いた直後は Chrome の自動再生制限で曲が始まらないことがあり、その場合はもう一度キーを押すか、サイトの再生ボタンをクリックする。

1. `ylist_hotkeys` フォルダを読み込み、[キーボードショートカット設定](chrome://extensions/shortcuts) で 4 つとも「グローバル」に変更する。
2. 拡張機能のアイコンをクリックし、サイトから書き出した JSON をプレイリストごとに登録する。

切り替え時は、サイト上の現在の内容を拡張機能側に退避してから次のプレイリストに置き換える。
アイコンは再生中に青いイコライザー、停止中に灰色の再生マークになる。
操作に失敗するとアイコンに `!` が表示され、マウスを重ねると原因を確認できる。
