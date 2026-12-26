// Cider's documented local API (v2, Cider 4.1). Cider asks you to allow it once.

const BASE = "http://127.0.0.1:10767/api/v2";

export function createCider({ token, saveToken }) {
  async function call(path, body, retried = false) {
    const response = await fetch(BASE + path, {
      method: body ? "POST" : "GET",
      headers: { ...(token() && { apptoken: token() }), ...(body && { "Content-Type": "application/json" }) },
      body: body && JSON.stringify(body),
      signal: AbortSignal.timeout(path === "/auth/request" ? 130_000 : 20_000),
    });
    const json = await response.json().catch(() => ({}));
    if (response.ok) return json.data;
    // No token yet, or it was removed in Cider's settings: ask once.
    if (!retried && response.status === 403 && path !== "/auth/request") {
      const data = await call("/auth/request", { app_name: "Cidrio DJ", scopes: ["playback", "queue", "library"] });
      await saveToken(data.token);
      return call(path, body, true);
    }
    throw new Error(json.error?.message ?? `Cider answered with error ${response.status}.`);
  }

  return {
    async search(term) {
      const data = await call(`/amapi/search?types=songs&limit=10&term=${encodeURIComponent(term)}`);
      return data?.results?.songs?.data ?? [];
    },
    async play(songs) {
      const [first, ...rest] = songs;
      await call("/playback/play-item", { type: "songs", id: first.id });
      for (const song of rest) await call("/queue/add-later", { type: "songs", id: song.id });
    },
    async queue(songs) {
      for (const song of songs) await call("/queue/add-later", { type: "songs", id: song.id });
    },
  };
}
