"use strict";

chrome.action.onClicked.addListener(async (tab) => {
  if (!tab.id) {
    return;
  }

  try {
    const [injection] = await chrome.scripting.executeScript({
      target: { tabId: tab.id, allFrames: false },
      files: ["unlock.js"],
      injectImmediately: true,
    });
    // unlock.js は 1 回目の実行で "on"（広告を非表示中）、2 回目で "off"（復元済み）を返す。
    // アイコンとタイトルはタブ単位で、ページ遷移すると Chrome が自動で既定値に戻す。
    const active = injection?.result === "on";
    // 通常は「広告入りブラウザ」、非表示中はその上に赤い斜線を重ねたアイコンにする。
    const prefix = active ? "hidden" : "icon";
    await chrome.action.setIcon({
      tabId: tab.id,
      path: Object.fromEntries([16, 32, 48, 128].map((size) => [size, `icons/${prefix}-${size}.png`])),
    });
    await chrome.action.setTitle({
      tabId: tab.id,
      title: active ? "広告を非表示中（クリックで復元）" : "邪魔な広告・操作制限を解除 / 復元",
    });
  } catch (error) {
    console.warn("Ad Nuisance Remover could not run on this page.", error);
  }
});
