// The DJ itself: ask an AI for songs, find them in Apple Music, play them.
// Same prompt and matching rules as the iPhone app.

export const PROVIDERS = {
  apple: { title: "Apple AI (on your iPhone)", model: "" },
  claude: { title: "Claude", model: "claude-haiku-5-5" },
  openai: { title: "ChatGPT", model: "gpt-6-luna" },
  gemini: { title: "Gemini", model: "gemini-3.8-flash" },
};

const instructions = (count) =>
  `You are a DJ choosing songs from the Apple Music catalogue. Pick ${count} real, released ` +
  `songs that fit the request, in a good listening order. Never invent songs. ` +
  `Answer with only a JSON array, no other text, in this form: ` +
  `[{"title": "Song name", "artist": "Artist name"}]`;

export async function askAI({ provider, key, model, request, count }) {
  const name = model || PROVIDERS[provider].model;
  const system = instructions(count);
  let url, headers, body;
  if (provider === "claude") {
    url = "https://api.anthropic.com/v1/messages";
    headers = { "x-api-key": key, "anthropic-version": "2023-06-01", "anthropic-dangerous-direct-browser-access": "true" };
    body = { model: name, max_tokens: 4096, system, messages: [{ role: "user", content: request }] };
  } else if (provider === "openai") {
    url = "https://api.openai.com/v1/chat/completions";
    headers = { Authorization: `Bearer ${key}` };
    body = { model: name, messages: [{ role: "system", content: system }, { role: "user", content: request }] };
  } else {
    url = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(name)}:generateContent`;
    headers = { "x-goog-api-key": key };
    body = { system_instruction: { parts: [{ text: system }] }, contents: [{ role: "user", parts: [{ text: request }] }] };
  }
  const response = await fetch(url, {
    method: "POST",
    headers: { ...headers, "Content-Type": "application/json" },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(90_000),
  });
  const json = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(json.error?.message ?? `${PROVIDERS[provider].title} answered with error ${response.status}.`);
  const text =
    provider === "claude" ? (json.content ?? []).filter((b) => b.type === "text").map((b) => b.text).join("")
    : provider === "openai" ? json.choices?.[0]?.message?.content ?? ""
    : (json.candidates?.[0]?.content?.parts ?? []).filter((p) => !p.thought).map((p) => p.text ?? "").join("");
  const ideas = readSongs(text).slice(0, count);
  if (!ideas.length) throw new Error("The answer didn't contain a song list. Try asking another way.");
  return ideas;
}

export function readSongs(text) {
  try {
    const list = JSON.parse(text.slice(text.indexOf("["), text.lastIndexOf("]") + 1));
    return list.filter((s) => s?.title && s?.artist);
  } catch {
    return [];
  }
}

const plain = (text = "") =>
  text.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase()
    .replace(/\([^)]*\)|\[[^\]]*\]/g, "").replace(/&/g, "and").replace(/[^\p{L}\p{N}]/gu, "");

const overlaps = (a, b) => !!a && !!b && (a.includes(b) || b.includes(a));

/** Nothing unless both title and artist match, so a wrong song is never played. */
export function best(idea, songs) {
  const title = plain(idea.title);
  const byArtist = songs.filter((s) => overlaps(plain(s.attributes?.artistName), plain(idea.artist)));
  return byArtist.find((s) => plain(s.attributes?.name) === title)
    ?? byArtist.find((s) => overlaps(plain(s.attributes?.name), title));
}

/** The same names the iPhone app uses to remember a DJ pick. */
export function markKeys(song) {
  if (!song) return [];
  const a = song.attributes ?? song;
  const keys = [song.id, a.playParams?.id, a.playParams?.catalogId].filter(Boolean).map(String);
  if (a.name && a.artistName) keys.push(`${a.name}|${a.artistName}`.toLowerCase());
  return keys;
}
