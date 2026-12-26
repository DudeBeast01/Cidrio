// Which songs the DJ picked, shared with the iPhone through the helper.

export function createMarks({ settings, save, changed }) {
  let list = new Set(settings().marks ?? []);
  let waiting = [];
  let revision = 0;
  let timer;
  let busy = false;
  let status = "off";

  const call = async (path, body) => {
    const { code, port } = settings();
    const response = await fetch(`http://127.0.0.1:${port}${path}`, {
      method: body ? "POST" : "GET",
      headers: { "X-Cidrio-Code": code, "X-Cidrio-From": "plugin", ...(body && { "Content-Type": "application/json" }) },
      body: body && JSON.stringify(body),
      signal: AbortSignal.timeout(6000),
    });
    if (!response.ok) throw new Error(response.status === 401 ? "wrong code" : `error ${response.status}`);
    return response.json();
  };

  const keep = async (next) => {
    list = new Set(next.slice(-600));
    settings().marks = [...list];
    await save();
  };

  async function exchange() {
    if (busy) return;
    if (!settings().code) { status = "off"; return changed(); }
    busy = true;
    try {
      while (waiting.length) {
        await call("/marks", waiting[0]);
        waiting.shift();
      }
      const shared = await call(`/marks?since=${revision}`);
      if (shared.marks && !waiting.length) {
        revision = shared.revision;
        await keep(shared.marks);
      }
      status = "connected";
    } catch (error) {
      // The exact reason, so a blocked connection can be told from a closed helper.
      status = error.message;
    }
    busy = false;
    changed();
  }

  return {
    get status() { return status; },
    has: (keys) => keys.some((k) => list.has(k)),
    async add(keys) {
      await keep([...[...list].filter((k) => !keys.includes(k)), ...keys]);
      if (settings().code) waiting.push({ add: keys, remove: [] });
      await exchange();
    },
    start() {
      clearInterval(timer);
      revision = 0;
      if (settings().code) waiting.push({ add: [...list], remove: [] });
      timer = setInterval(exchange, 4000);
      return exchange();
    },
  };
}
