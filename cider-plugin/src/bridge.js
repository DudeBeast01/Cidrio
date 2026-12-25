// Carries messages between the helper on this computer and Sid's window.
import { blocks, contentsOf, find, pressEnter, type } from "./dom.js";

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

export function createBridge({ settings, changed }) {
  let running = 0;
  let status = "off";
  let note = "";

  const call = async (path, body) => {
    const { code, port } = settings();
    const response = await fetch(`http://127.0.0.1:${port}${path}`, {
      method: body ? "POST" : "GET",
      headers: { "X-Cidrio-Code": code, ...(body && { "Content-Type": "application/json" }) },
      body: body && JSON.stringify(body),
      signal: AbortSignal.timeout(35_000),
    });
    if (!response.ok) throw new Error(response.status === 401 ? "Wrong code" : `Helper said ${response.status}`);
    return response.json();
  };

  const setStatus = (value) => {
    if (value === status) return;
    status = value;
    changed();
  };

  const sidState = () => {
    const { paths } = settings();
    if (!paths?.input || !paths?.conversation) return "untaught";
    return find(paths.input) && find(paths.conversation) ? "ready" : "closed";
  };

  async function send(text) {
    const { paths } = settings();
    const input = find(paths?.input);
    if (!input) return "Open Sid on your computer, then send that again.";
    if (contentsOf(input)) return "Sid's text box on your computer already has something in it.";
    type(input, text);
    await sleep(150);
    const button = find(paths.send);
    if (button) button.click();
    else pressEnter(input);
    await sleep(600);
    return contentsOf(find(paths.input) ?? input) ? "Typed it, but Sid didn't take it." : "";
  }

  async function listen(run) {
    while (run === running) {
      try {
        const { messages } = await call("/plugin/inbox");
        for (const text of messages) if (run === running) note = await send(text);
      } catch {
        await sleep(3000);
      }
    }
  }

  async function report(run) {
    let last = "";
    let at = 0;
    while (run === running) {
      try {
        const sid = sidState();
        const area = sid === "ready" ? find(settings().paths.conversation) : null;
        const state = { sid, note, blocks: area ? blocks(area) : null };
        const snapshot = JSON.stringify(state);
        if (snapshot !== last || Date.now() - at > 5000) {
          await call("/plugin/state", state);
          last = snapshot;
          at = Date.now();
        }
        setStatus(sid);
      } catch (error) {
        last = "";
        setStatus(error.message === "Wrong code" ? "wrong-code" : "no-helper");
      }
      await sleep(700);
    }
  }

  return {
    get status() { return status; },
    start() {
      const run = ++running;
      if (!settings().code) return setStatus("off");
      report(run);
      listen(run);
    },
    stop() {
      running++;
      setStatus("off");
    },
  };
}
