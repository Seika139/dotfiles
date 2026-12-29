import { parsePlaylist } from "./playlists.js";

const status = document.getElementById("status");
const load = async () => ({ playlists: [], current: -1, ...(await chrome.storage.local.get(["playlists", "current"])) });

async function render() {
  const { playlists, current } = await load();
  document.getElementById("empty").hidden = playlists.length > 0;
  document.getElementById("list").replaceChildren(...playlists.map((playlist, index) => createRow(playlist, index === current)));
}

function createRow({ name, items }, selected) {
  const row = document.getElementById("row").content.cloneNode(true).firstElementChild;
  if (selected) row.setAttribute("aria-current", "true");
  row.querySelector(".name").textContent = name;
  row.querySelector(".count").textContent = `${items.filter((item) => item.type === "track").length} 曲`;
  const remove = row.querySelector("button");
  remove.ariaLabel = `${name} を削除`;
  remove.addEventListener("click", async () => {
    if (!confirm(`「${name}」を削除しますか？`)) return;
    const state = await load();
    const at = state.playlists.findIndex((playlist) => playlist.name === name);
    if (at < 0) return;
    state.playlists.splice(at, 1);
    if (at <= state.current) state.current--;
    await chrome.storage.local.set(state);
  });
  return row;
}

async function renderKeys() {
  for (const { name, shortcut } of await chrome.commands.getAll()) {
    const key = document.querySelector(`[data-command="${name}"] kbd`);
    if (!key) continue;
    key.textContent = shortcut || "未設定";
    key.classList.toggle("unset", !shortcut);
  }
}

async function register(files) {
  const messages = [];
  for (const file of files) {
    const name = file.name.replace(/\.json$/i, "");
    try {
      const items = parsePlaylist(await file.text());
      const { playlists } = await load();
      const at = playlists.findIndex((playlist) => playlist.name === name);
      if (at >= 0 && !confirm(`「${name}」を上書きしますか？`)) continue;
      playlists[at < 0 ? playlists.length : at] = { name, items };
      await chrome.storage.local.set({ playlists });
      messages.push(`「${name}」を登録しました。`);
    } catch (error) {
      messages.push(`「${name}」は登録できません。${error.message}`);
    }
  }
  status.textContent = messages.join("\n");
}

const files = document.getElementById("files");
files.addEventListener("change", async () => {
  await register([...files.files]);
  files.value = "";
});

// 枠の外に落としてもページがファイルに置き換わらないよう、ページ全体で受け取る。
addEventListener("dragover", (event) => {
  event.preventDefault();
  document.body.classList.add("dragging");
});
addEventListener("dragleave", (event) => {
  if (!event.relatedTarget) document.body.classList.remove("dragging");
});
addEventListener("drop", (event) => {
  event.preventDefault();
  document.body.classList.remove("dragging");
  register([...event.dataTransfer.files]);
});

// chrome:// のページは通常のリンクでは開けない。
document.getElementById("change-keys").addEventListener("click", () => chrome.tabs.create({ url: "chrome://extensions/shortcuts" }));
addEventListener("focus", renderKeys);

chrome.storage.onChanged.addListener(render);
render();
renderKeys();
