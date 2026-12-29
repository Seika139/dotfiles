// サイトの再生ボタンの表示を監視し、再生中かどうかをアイコンに反映させる。
// 拡張機能の更新時に同じタブへ再度入るため、変数はブロック内に閉じる。
{
  const button = document.getElementById("playPauseButton");
  const send = (playing) => {
    // 更新前の古いスクリプトからは送信できないので何もしない。
    if (chrome.runtime?.id) chrome.runtime.sendMessage({ playing });
  };
  if (button) {
    const report = () => send(button.getAttribute("aria-label") === "一時停止");
    new MutationObserver(report).observe(button, { attributeFilter: ["aria-label"] });
    addEventListener("pagehide", () => send(false));
    addEventListener("pageshow", report);
    report();
  }
}
