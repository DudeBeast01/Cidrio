import { addCustomButton, addMainMenuEntry, AppleMusic, createModal, definePluginContext, saveConfig, useCider } from "@ciderapp/pluginkit";
import { createCider } from "./cider.js";
import { askAI, best, markKeys, PROVIDERS } from "./dj.js";
import { createMarks } from "./marks.js";
import { plugin as info } from "./plugin.config.js";

const DEFAULTS = { provider: "gemini", keys: {}, models: {}, count: 15, code: "", port: 10790, token: "", marks: [] };

function settings() {
  const config = useCider().config.getRef();
  const plugins = (config.plugins ??= {});
  const saved = (plugins[info.identifier] ??= {});
  for (const [key, value] of Object.entries(DEFAULTS)) saved[key] ??= structuredClone(value);
  return saved;
}

const save = async () => { await saveConfig(); };

const FIELD = "box-sizing:border-box;width:100%;padding:8px 10px;border-radius:10px;border:1px solid #8886;background:#000;color:#fff;font:inherit";
const BUTTON = "padding:8px 16px;border-radius:999px;border:1px solid #8886;background:#2c2c2e;color:#fff;cursor:pointer;font:inherit";
const SPARKLE = "background:linear-gradient(90deg,#b06cff,#ff5fa2,#ffa24c);-webkit-background-clip:text;color:transparent;font-weight:600";

function setup() {
  let refresh = () => {};
  let mix = [];
  let request = "";
  const marks = createMarks({ settings, save, changed: () => refresh() });
  const cider = createCider({
    token: () => settings().token,
    saveToken: async (token) => { settings().token = token; await save(); },
  });

  // The "AI DJ" notice while one of its picks is playing.
  const notice = document.createElement("div");
  notice.dataset.cidrioNotice = "";
  notice.style.cssText =
    "position:fixed;right:18px;bottom:110px;z-index:2147483000;pointer-events:none;display:none;" +
    "background:#000d;border:1px solid #fff3;border-radius:999px;padding:6px 14px;font:13px system-ui";
  notice.innerHTML = `<span style="${SPARKLE}">✨ AI DJ</span>`;
  document.body.append(notice);
  setInterval(() => {
    let playing = null;
    try { playing = AppleMusic.nowPlayingItem; } catch {}
    notice.style.display = marks.has(markKeys(playing)) ? "block" : "none";
  }, 1500);

  function open() {
    const s = settings();
    const { dialogElement, openDialog, closeDialog } = createModal({ escClose: true });
    dialogElement.style.cssText =
      "width:460px;max-width:92vw;max-height:86vh;overflow:auto;border-radius:18px;border:1px solid #8884;padding:20px;background:#1c1c1e;color:#fff;font:14px system-ui";
    dialogElement.innerHTML = `
      <h2 style="margin:0 0 12px;font-size:20px"><span style="${SPARKLE}">✨</span> Cidrio DJ</h2>
      <textarea data-request rows="2" placeholder="A mood, a moment, an artist…" style="${FIELD}"></textarea>
      <div style="display:flex;gap:8px;margin:8px 0">
        <select data-provider style="${FIELD}">${Object.entries(PROVIDERS).map(([id, p]) => `<option value="${id}">${p.title}</option>`).join("")}</select>
        <select data-count style="${FIELD}">${[10, 15, 20, 30].map((n) => `<option value="${n}">${n} songs</option>`).join("")}</select>
      </div>
      <input data-key type="password" placeholder="API key" style="${FIELD}">
      <input data-model style="${FIELD};margin-top:8px">
      <p data-note style="margin:6px 0 10px;opacity:.6;font-size:12px">Your key is saved in Cider's plugin settings on this computer.</p>
      <button data-make style="${BUTTON}">Make My Mix</button>
      <p data-message style="opacity:.85"></p>
      <ol data-songs style="padding-left:20px;margin:0 0 10px"></ol>
      <div data-actions style="display:none;gap:8px;margin-bottom:12px">
        <button data-play style="${BUTTON}">Play</button>
        <button data-queue style="${BUTTON}">Add to Queue</button>
      </div>
      <details>
        <summary style="cursor:pointer">Share with your iPhone</summary>
        <p style="opacity:.7">Run the Cidrio helper, then enter its code here and in Cidrio's Settings.</p>
        <div style="display:flex;gap:8px"><input data-code maxlength="6" inputmode="numeric" placeholder="Six-digit code" style="${FIELD}"><button data-connect style="${BUTTON}">Save</button></div>
        <p data-sync style="opacity:.85"></p>
      </details>
      <div style="text-align:right;margin-top:10px"><button data-close style="${BUTTON}">Close</button></div>`;
    const $ = (name) => dialogElement.querySelector(`[data-${name}]`);
    const say = (text) => { $("message").textContent = text; };

    const showProvider = () => {
      $("key").value = s.keys[s.provider] ?? "";
      $("model").value = s.models[s.provider] ?? "";
      $("model").placeholder = `Model (${PROVIDERS[s.provider].model})`;
      // Apple's model runs on the iPhone, so there is no key to enter.
      for (const name of ["key", "model", "note"]) $(name).style.display = s.provider === "apple" ? "none" : "";
    };
    const showMix = () => {
      $("songs").replaceChildren(...mix.map((song) => {
        const item = document.createElement("li");
        item.textContent = `${song.attributes.name} — ${song.attributes.artistName}`;
        return item;
      }));
      $("actions").style.display = mix.length ? "flex" : "none";
    };

    $("request").value = request;
    $("provider").value = s.provider;
    $("count").value = String(s.count);
    $("code").value = s.code;
    showProvider();
    showMix();
    refresh = () => {
      const status = marks.status;
      $("sync").textContent = status === "off" ? "" : status === "connected" ? "Connected to the helper." : `Can't reach the helper (${status}).`;
    };
    refresh();

    $("request").oninput = () => { request = $("request").value; };
    $("provider").onchange = async () => { s.provider = $("provider").value; showProvider(); await save(); };
    $("count").onchange = async () => { s.count = Number($("count").value); await save(); };
    $("key").onchange = async () => { s.keys[s.provider] = $("key").value.trim(); await save(); };
    $("model").onchange = async () => { s.models[s.provider] = $("model").value.trim(); await save(); };
    $("connect").onclick = async () => { s.code = $("code").value.trim(); await save(); await marks.start(); };
    $("close").onclick = () => { refresh = () => {}; closeDialog(); };

    $("make").onclick = async () => {
      const key = s.keys[s.provider];
      if (!request.trim()) return say("Say what you want to hear first.");
      const apple = s.provider === "apple";
      if (!apple && !key) return say("Enter your API key first.");
      $("make").disabled = true;
      try {
        say(`Asking ${PROVIDERS[s.provider].title}…`);
        const answer = apple
          ? await marks.askPhone(request, s.count)
          : { songs: await askAI({ provider: s.provider, key, model: s.models[s.provider], request, count: s.count }) };
        const ideas = answer.songs;
        say("Finding the songs… (if Cider asks, allow Cidrio DJ)");
        const found = [];
        for (const idea of ideas) {
          const song = best(idea, await cider.search(`${idea.title} ${idea.artist}`));
          if (song && !found.some((f) => f.id === song.id)) found.push(song);
        }
        // Apple's small model can name songs that don't exist, so fill the gap by search.
        for (const term of answer.searches ?? []) {
          if (found.length >= s.count) break;
          const extra = (await cider.search(term)).filter((x) => !found.some((f) => f.id === x.id));
          found.push(...extra.slice(0, Math.min(5, s.count - found.length)));
        }
        mix = found;
        say(found.length ? `${found.length} songs` : "None of those songs were in Apple Music.");
        showMix();
      } catch (error) {
        say(error.message);
      }
      $("make").disabled = false;
    };

    for (const action of ["play", "queue"]) {
      $(action).onclick = async () => {
        try {
          await marks.add(mix.flatMap(markKeys));
          await cider[action](mix);
          say(action === "play" ? "Playing your mix." : "Added to the queue.");
        } catch (error) {
          say(error.message);
        }
      };
    }
    openDialog();
  }

  addMainMenuEntry({ label: "Cidrio DJ", onClick: open });
  try {
    addCustomButton({ element: "✨", location: "chrome-top/right", title: "Cidrio DJ", onClick: open });
  } catch (error) {
    console.warn("Cidrio DJ: no top bar button", error);
  }
  marks.start();
}

const { plugin } = definePluginContext({ ...info, setup });
export default plugin;
