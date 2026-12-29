// 登録用 JSON をサイトの書き出し形式から読み取る。安全確認の結果は信用せず、サイト側で確認し直させる。
export function parsePlaylist(text) {
  const data = JSON.parse(text);
  const source = Array.isArray(data) ? data : data?.playlist;
  if (!Array.isArray(source)) throw new Error("playlist 配列がありません");
  const items = source
    .filter((item) => item?.type === "track" || item?.type === "heading")
    .map((item) => ({ ...item, id: String(item.id || crypto.randomUUID()), safety_status: "UNCHECKED" }));
  if (!items.some((item) => item.type === "track")) throw new Error("曲がありません");
  return items;
}

// サイト上の内容を退避し、次のプレイリストへ進めた状態を返す。
export function advancePlaylist({ playlists, current }, siteItems) {
  const saved = [...playlists];
  let from = current;
  // 空のときは、ブラウザデータの削除で消えた可能性があるため上書きしない。
  if (siteItems.length) {
    const ids = new Set(siteItems.map((item) => item.id));
    const matches = (playlist) => playlist?.items.some((item) => ids.has(item.id));
    from = matches(saved[current]) ? current : saved.findIndex(matches);
    if (from < 0) from = saved.push({ name: `サイトから退避 ${new Date().toLocaleString("ja-JP")}` }) - 1;
    saved[from] = { ...saved[from], items: siteItems };
  }
  return { playlists: saved, current: (from + 1) % saved.length, switched: (from + 1) % saved.length !== from };
}
