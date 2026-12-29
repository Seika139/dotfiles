import { advancePlaylist } from "./playlists.js";

const BUTTONS = { "play-pause": "playPauseButton", previous: "prevButton", next: "nextButton" };
const YLIST_URLS = ["https://www.tanukistar.com/ylist/", "https://www.tanukistar.com/ylist/?*", "https://www.tanukistar.com/ylist/index.php*"];
let busy = false;

// 拡張機能の読み込み・更新前から開いているタブには content script が入らないため、ここで入れる。
chrome.runtime.onInstalled.addListener(async () => {
  for (const { id } of await chrome.tabs.query({ url: YLIST_URLS })) {
    chrome.scripting.executeScript({ target: { tabId: id }, files: ["playback-state.js"] }).catch(console.error);
  }
});

chrome.action.onClicked.addListener(() => chrome.runtime.openOptionsPage());

// shortcut: 複数の ylist タブで同時に再生すると最後に変化したタブの状態になる。併用するようになったらタブごとに管理する。
chrome.runtime.onMessage.addListener(({ playing }) => {
  const name = playing ? "playing" : "idle";
  chrome.action.setIcon({ path: Object.fromEntries([16, 32, 48, 128].map((size) => [size, `icons/${name}-${size}.png`])) });
});

chrome.commands.onCommand.addListener(async (command) => {
  try {
    await run(command);
    await chrome.action.setBadgeText({ text: "" });
    await chrome.action.setTitle({ title: "YList Hotkeys: 設定を開く" });
  } catch (error) {
    console.error(error);
    await chrome.action.setBadgeText({ text: "!" });
    await chrome.action.setTitle({ title: `YList Hotkeys: ${error.message}` });
  }
});

async function run(command) {
  // タブの準備中や切り替え中の連打で、二重に開いたり切り替えたりしない。
  if (busy) return;
  busy = true;
  try {
    const { tabId, opened } = await ensureTab();
    if (command === "switch-playlist") await switchPlaylist(tabId);
    else await inPage(tabId, (id) => document.getElementById(id).click(), BUTTONS[command]);
    if (opened) await checkAutoplay(tabId);
  } finally {
    busy = false;
  }
}

// ylist のタブを返す。なければ開き、操作できる状態になるまで待つ。
async function ensureTab() {
  const tabs = await chrome.tabs.query({ url: YLIST_URLS });
  // 複数開いているときは、再生中のタブ、次に最後に使ったタブを優先する。
  tabs.sort((a, b) => b.audible - a.audible || b.lastAccessed - a.lastAccessed);
  const [tab] = tabs;
  if (tab && !tab.discarded && tab.status === "complete") return { tabId: tab.id, opened: false };

  let tabId = tab?.id;
  if (!tab) tabId = await openTab();
  else if (tab.discarded) await chrome.tabs.reload(tabId);

  for (let i = 0; i < 120; i++) {
    await new Promise((resolve) => setTimeout(resolve, 500));
    const { status } = await chrome.tabs.get(tabId);
    if (status === "complete" && (await inPage(tabId, isReady))) return { tabId, opened: true };
  }
  throw new Error("ylist の準備が 60 秒以内に終わりませんでした");
}

// 開いた直後の再生は Chrome の自動再生制限で止められることがある。サイトは再生中の表示のままになるため、停止中に戻す。
async function checkAutoplay(tabId) {
  for (let i = 0; i < 10; i++) {
    await new Promise((resolve) => setTimeout(resolve, 500));
    if (!(await inPage(tabId, isBlocked))) return;
  }
  await inPage(tabId, () => pausePlayback());
  throw new Error("Chrome が自動再生を止めました。もう一度キーを押すか、サイトの再生ボタンをクリックしてください");
}

async function openTab() {
  const url = YLIST_URLS[0];
  // 一度も表示されていないタブでは Chrome が再生を保留するため、前面のタブとして開く。
  const windows = await chrome.windows.getAll({ windowTypes: ["normal"] });
  if (windows.length) return (await chrome.tabs.create({ url, windowId: (windows.find((w) => w.focused) ?? windows[0]).id })).id;
  return (await chrome.windows.create({ url })).tabs[0].id;
}

async function switchPlaylist(tabId) {
  const siteItems = await inPage(tabId, readItems);
  if (!siteItems) throw new Error("サイトが安全確認中または受信中です");
  const { playlists = [], current = -1 } = await chrome.storage.local.get(["playlists", "current"]);
  if (!playlists.length) throw new Error("プレイリストが登録されていません");
  const { switched, ...state } = advancePlaylist({ playlists, current }, siteItems);
  // サイトを書き換える前に退避を完了させる。
  await chrome.storage.local.set(state);
  if (switched) await inPage(tabId, replaceItems, state.playlists[state.current].items);
}

async function inPage(tabId, func, ...args) {
  const [{ result }] = await chrome.scripting.executeScript({ target: { tabId }, world: "MAIN", func, args });
  return result;
}

// 以下の関数はページ内で実行され、サイトの app.js が持つ変数と関数を使う。
/* global items:writable, currentItemIndex:writable, playbackRequestId:writable, awaitingVideoId:writable, autoAdvancePending:writable */
/* global player, playbackActive, monitorTimer, safetyAuditRunning, transferImportRunning, pausePlayback, normalizeItem, renderEditor, auditExistingPlaylist, saveItems, advance */
function isReady() {
  return typeof player?.loadVideoById === "function" && !safetyAuditRunning;
}

function isBlocked() {
  return playbackActive && player.getPlayerState() === -1;
}

function readItems() {
  return safetyAuditRunning || transferImportRunning ? null : items;
}

async function replaceItems(next) {
  playbackRequestId++;
  clearInterval(monitorTimer);
  awaitingVideoId = null;
  autoAdvancePending = false;
  pausePlayback();
  currentItemIndex = -1;
  items = next.map(normalizeItem).filter(Boolean);
  renderEditor();
  await auditExistingPlaylist();
  saveItems();
  if (currentItemIndex < 0) advance(1);
}
