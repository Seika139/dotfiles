// 実行: node --test chrome_extensions/ylist_hotkeys/playlists.test.js
import assert from "node:assert/strict";
import { test } from "node:test";
import { advancePlaylist, parsePlaylist } from "./playlists.js";

const list = (name, ...ids) => ({ name, items: ids.map((id) => ({ id, type: "track" })) });
const a = list("A", "a1", "a2");
const b = list("B", "b1");

test("サイトでの編集を退避して次へ進み、末尾の次は先頭に戻る", () => {
  const edited = list("A", "a1", "a3").items;
  const state = advancePlaylist({ playlists: [a, b], current: 0 }, edited);
  assert.deepEqual(state, { playlists: [{ name: "A", items: edited }, b], current: 1, switched: true });
  assert.equal(advancePlaylist(state, b.items).current, 0);
});

test("未登録の内容は、登録済みを上書きせず追加する", () => {
  const { playlists, current } = advancePlaylist({ playlists: [a, b], current: 0 }, list("", "x").items);
  assert.deepEqual(playlists.slice(0, 2), [a, b]);
  assert.equal(playlists[2].items[0].id, "x");
  assert.equal(current, 0);
});

test("サイトが空なら退避しない", () => {
  assert.deepEqual(advancePlaylist({ playlists: [a, b], current: 0 }, []), { playlists: [a, b], current: 1, switched: true });
});

test("書き出し形式を読み、安全確認の結果は引き継がない", () => {
  const [item] = parsePlaylist(JSON.stringify({ playlist: [{ type: "track", safety_status: "SAFE" }] }));
  assert.equal(item.safety_status, "UNCHECKED");
  assert.ok(item.id);
  assert.throws(() => parsePlaylist("{}"));
  assert.throws(() => parsePlaylist("[]"));
});
