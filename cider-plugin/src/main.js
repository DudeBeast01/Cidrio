import { addMainMenuEntry, createModal, definePluginContext, saveConfig, useCider } from "@ciderapp/pluginkit";
import { createBridge } from "./bridge.js";
import { find, outline, pathTo } from "./dom.js";
import { pick } from "./pick.js";
import { plugin as info } from "./plugin.config.js";

const STATUS = {
  off: "Enter the code the helper shows.",
  "no-helper": "Can't reach the helper. Is it running?",
  "wrong-code": "The helper says that code is wrong.",
  untaught: "Connected. Now teach it where Sid is.",
  closed: "Connected. Open Sid to use it from your phone.",
  ready: "Connected. Sid is ready for your phone.",
};

const STEPS = [
  ["input", "Click Sid's text box", "textarea, input, [contenteditable]:not([contenteditable=false])"],
  ["send", "Click Sid's send button", "button, [role=button]"],
  ["conversation", "Point at Sid's whole conversation and click it", null],
];

function settings() {
  const config = useCider().config.getRef();
  const plugins = (config.plugins ??= {});
  return (plugins[info.identifier] ??= { code: "", port: 10790, paths: {} });
}

function setup() {
  let refresh = () => {};
  const bridge = createBridge({ settings, changed: () => refresh() });

  function open() {
    const { dialogElement, openDialog, closeDialog } = createModal({ escClose: true });
    dialogElement.style.cssText =
      "width:420px;max-width:90vw;border-radius:16px;border:1px solid #8884;padding:20px;background:#1c1c1e;color:#fff;font:14px system-ui";
    dialogElement.innerHTML = `
      <h2 style="margin:0 0 8px;font-size:18px">Cidrio Sid Link</h2>
      <p data-status style="margin:0 0 14px;opacity:.8"></p>
      <label style="display:block;margin-bottom:12px">Code
        <input data-code inputmode="numeric" maxlength="6" style="margin-left:8px;width:90px;padding:6px;border-radius:8px;border:1px solid #8886;background:#000;color:#fff">
      </label>
      <p style="margin:0 0 12px;opacity:.7">To teach it: open Sid, send him one message, come back here and press Teach Sid.</p>
      <div style="display:flex;gap:8px;flex-wrap:wrap">
        <button data-save>Save code</button>
        <button data-teach>Teach Sid</button>
        <button data-report>Copy report</button>
        <button data-close>Close</button>
      </div>`;
    for (const button of dialogElement.querySelectorAll("button")) {
      button.style.cssText = "padding:7px 14px;border-radius:999px;border:1px solid #8886;background:#2c2c2e;color:#fff;cursor:pointer";
    }
    const $ = (name) => dialogElement.querySelector(`[data-${name}]`);
    const close = () => { refresh = () => {}; closeDialog(); };
    refresh = () => { $("status").textContent = STATUS[bridge.status]; };
    $("code").value = settings().code;
    refresh();

    $("save").onclick = async () => {
      settings().code = $("code").value.trim();
      bridge.start();
      await saveConfig();
    };
    $("close").onclick = close;
    $("teach").onclick = async () => {
      close();
      const paths = {};
      for (const [key, message, narrow] of STEPS) {
        const element = await pick(message, narrow);
        if (!element) return open();
        paths[key] = pathTo(element);
      }
      settings().paths = paths;
      await saveConfig();
      open();
    };
    $("report").onclick = async () => {
      const paths = settings().paths ?? {};
      const report = [`status: ${bridge.status}`];
      for (const [key] of STEPS) {
        report.push(`\n[${key}] ${JSON.stringify(paths[key] ?? null)}`, ...outline(find(paths[key])));
      }
      await navigator.clipboard.writeText(report.join("\n"));
      $("status").textContent = "Report copied. It holds layout names only, no chat text.";
    };
    openDialog();
  }

  addMainMenuEntry({ label: "Cidrio Sid Link", onClick: open });
  bridge.start();
}

const { plugin } = definePluginContext({ ...info, setup });
export default plugin;
