// End to end with a stand-in chat page: the real helper, the built plugin, and
// requests shaped like the iPhone's. It does not prove anything about real Sid.
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { readFileSync } from "node:fs";
import { createServer } from "node:http";
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);
let chromium;
try { ({ chromium } = require("playwright")); } catch {
  console.log("Playwright isn't installed, so the browser test was skipped.");
  process.exit(0);
}

const page_ = `<!doctype html><body>
<div id="panel"><div class="chat"><div class="list"><div class="msg">Hi, what should we do?</div></div></div>
<textarea placeholder="Ask Sid"></textarea><button aria-label="Send"><span>Go</span></button></div>
<script>
  const config = {};
  window.CiderApp = { config: { getRef: () => config, saveConfig: async () => ({}) } };
  window.menu = [];
  // PluginKit reads a few other host objects as it loads; Cider provides them.
  window.__PLUGINSYS__ = { ContextMenu: {}, Dialog: {}, Composables: {}, Components: { MainMenu: { addMenuItem: (i) => (menu.push(i), i), removeMenuItem() {} } } };
  const box = document.querySelector("textarea");
  let typed = "";
  box.addEventListener("input", () => (typed = box.value));   // like a framework model
  const say = () => {
    if (!typed) return;
    const add = (t) => document.querySelector(".list").insertAdjacentHTML("beforeend", '<div class="msg"></div>') ||
      (document.querySelector(".list").lastElementChild.textContent = t);
    add(typed); add("Done: " + typed);
    typed = box.value = "";
  };
  document.querySelector("button").addEventListener("click", say);
</script>
<script type="module">import p from "/plugin.js"; p.setup(); window.ready = true;</script>`;

const site = createServer((req, res) => {
  const js = req.url === "/plugin.js";
  res.writeHead(200, { "Content-Type": js ? "text/javascript" : "text/html" });
  res.end(js ? readFileSync(new URL("../dist/plugin.js", import.meta.url)) : page_);
}).listen(0);

const helper = spawn(process.execPath, [new URL("../helper/cidrio-helper.mjs", import.meta.url).pathname], {
  env: { ...process.env, CIDRIO_PORT: "10790", CIDRIO_CODE: "123456" }, stdio: "pipe",
});
await new Promise((r) => helper.stdout.once("data", r));

const phone = async (path, body, code = "123456") => {
  const r = await fetch(`http://127.0.0.1:10790${path}`, {
    method: body ? "POST" : "GET",
    headers: { "X-Cidrio-Code": code },
    body: body && JSON.stringify(body),
  });
  return { status: r.status, json: await r.json() };
};
const until = async (check) => {
  for (let i = 0; i < 100; i++) {
    const { json } = await phone("/app/state");
    if (check(json)) return json;
    await new Promise((r) => setTimeout(r, 200));
  }
  throw new Error("timed out");
};

const browser = await chromium.launch();
try {
  const page = await browser.newPage();
  const errors = [];
  page.on("pageerror", (e) => errors.push(e.message));
  page.on("console", (m) => m.type() === "error" && errors.push(m.text()));
  await page.goto(`http://localhost:${site.address().port}/`);
  await page.waitForFunction(() => window.ready);

  assert.equal((await phone("/app/state", null, "000000")).status, 401, "wrong code refused");
  assert.equal((await phone("/app/send", { text: "too early" })).status, 503, "no plugin yet");

  await page.evaluate(() => menu[0].onClick());
  await page.fill("[data-code]", "123456");
  await page.click("[data-save]");
  await until((s) => s.plugin && s.sid === "untaught");

  await page.click("[data-teach]");
  await page.click("textarea");
  await page.click("button[aria-label=Send] span");
  await page.hover(".msg");
  await page.keyboard.press("ArrowUp");
  await page.click(".msg");
  await until((s) => s.sid === "ready" && s.blocks.length === 1);

  assert.equal((await phone("/app/send", { text: "add three like this" })).status, 200);
  const done = await until((s) => s.blocks.length === 3);
  assert.equal(done.blocks[2], "Done: add three like this");
  assert.equal(done.note, "");

  await page.evaluate(() => (document.querySelector("#panel").style.display = "none"));
  const closed = await until((s) => s.sid === "closed");
  assert.equal(closed.blocks.length, 3, "conversation stays on the phone");
  await phone("/app/send", { text: "hello" });
  await until((s) => s.note.startsWith("Open Sid"));

  assert.deepEqual(errors, []);
  console.log("All checks passed.");
} finally {
  await browser.close();
  helper.kill();
  site.close();
}
