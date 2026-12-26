// End to end with a stand-in Cider page: the built plugin, the real helper, and
// faked AI and Cider APIs. It does not prove anything about real Cider.
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { readFileSync, rmSync } from "node:fs";
import { createServer } from "node:http";
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);
let chromium;
try { ({ chromium } = require("playwright")); } catch {
  console.log("Playwright isn't installed, so the browser test was skipped.");
  process.exit(0);
}

const html = `<!doctype html><body><script>
  const config = {};
  window.CiderApp = { config: { getRef: () => config, saveConfig: async () => ({}) } };
  window.menu = []; window.buttons = [];
  const store = { nowPlayingItem: null }; window.store = store;
  window.__PLUGINSYS__ = { ContextMenu: {}, Dialog: {}, Composables: {}, Stores: { appleMusicStore: store },
    Components: { MainMenu: { addMenuItem: (i) => (menu.push(i), i) }, CustomButtons: { addCustomButton: (b) => buttons.push(b) } } };
</script><script type="module">import p from "/plugin.js"; p.setup(); window.ready = true;</script>`;

const site = createServer((req, res) => {
  const js = req.url === "/plugin.js";
  res.writeHead(200, { "Content-Type": js ? "text/javascript" : "text/html" });
  res.end(js ? readFileSync(new URL("../dist/plugin.js", import.meta.url)) : html);
}).listen(0);

const marksFile = new URL("../helper/marks.json", import.meta.url);
rmSync(marksFile, { force: true });
const helper = spawn(process.execPath, [new URL("../helper/cidrio-helper.mjs", import.meta.url).pathname], {
  env: { ...process.env, CIDRIO_CODE: "123456" }, stdio: "pipe",
});
await new Promise((r) => helper.stdout.once("data", r));
const phone = async (path, body, code = "123456") => {
  const r = await fetch(`http://127.0.0.1:10790${path}`, {
    method: body ? "POST" : "GET", headers: { "X-Cidrio-Code": code }, body: body && JSON.stringify(body),
  });
  return { status: r.status, json: await r.json() };
};

const browser = await chromium.launch();
try {
  const page = await browser.newPage();
  const errors = [];
  const calls = [];
  page.on("pageerror", (e) => errors.push(e.message));
  const cors = { "access-control-allow-origin": "*", "access-control-allow-headers": "*" };
  const answer = (route, status, json) => route.fulfill({ status, headers: cors, json });
  await page.route("https://generativelanguage.googleapis.com/**", (route) =>
    answer(route, 200, { candidates: [{ content: { parts: [{ text: '```json\n[{"title":"Maneater","artist":"Daryl Hall & John Oates"},{"title":"Nope","artist":"Nobody"}]\n```' }] } }] }));
  await page.route("http://127.0.0.1:10767/**", (route) => {
    const request = route.request();
    if (request.method() === "OPTIONS") return answer(route, 204, {});
    const path = new URL(request.url()).pathname.replace("/api/v2", "");
    calls.push(path);
    if (path === "/auth/request") return answer(route, 200, { data: { token: "t" } });
    if (!request.headers().apptoken) return answer(route, 403, { error: { message: "no token" } });
    const song = { id: "7", type: "songs", attributes: { name: "Maneater", artistName: "Daryl Hall & John Oates" } };
    return answer(route, 200, { data: { results: { songs: { data: [song] } } } });
  });

  await page.goto(`http://localhost:${site.address().port}/`);
  await page.waitForFunction(() => window.ready);
  assert.equal(await page.evaluate(() => buttons.length), 1, "top bar button");

  await page.evaluate(() => menu[0].onClick());
  await page.fill("[data-request]", "80s");
  await page.fill("[data-key]", "k");
  await page.locator("[data-key]").blur();
  await page.click("summary");
  await page.fill("[data-code]", "123456");
  await page.click("[data-connect]");
  await page.click("[data-make]");
  await page.waitForSelector("[data-songs] li");
  assert.equal(await page.locator("[data-songs] li").count(), 1, "only real matches");
  await page.click("[data-play]");
  await page.waitForFunction(() => document.querySelector("[data-message]").textContent === "Playing your mix.");
  assert(calls.includes("/auth/request") && calls.includes("/playback/play-item"));

  // Cider to iPhone.
  const shared = (await phone("/marks")).json;
  assert(shared.marks.includes("maneater|daryl hall & john oates"));
  assert.equal(shared.plugin, true);

  // Cider asks the iPhone's model. This stands in for the app.
  await phone("/marks?apple=1");
  const app = setInterval(async () => {
    const { json } = await phone("/marks?apple=1");
    if (json.job) await phone("/answer", { id: json.job.id, songs: [{ title: "Maneater", artist: "Daryl Hall & John Oates" }], searches: [] });
  }, 500);
  await page.selectOption("[data-provider]", "apple");
  assert.equal(await page.isVisible("[data-key]"), false);
  await page.evaluate(() => (document.querySelector("[data-message]").textContent = ""));
  await page.click("[data-make]");
  await page.waitForFunction(() => document.querySelector("[data-message]").textContent === "1 songs", null, { timeout: 20_000 });
  clearInterval(app);

  // iPhone to Cider: the notice follows what's playing.
  await phone("/marks", { add: ["phone song|someone"] });
  await page.evaluate(() => (store.nowPlayingItem = { attributes: { name: "Phone Song", artistName: "Someone" } }));
  await page.waitForSelector("[data-cidrio-notice]", { state: "visible", timeout: 10_000 });
  await phone("/marks", { remove: ["phone song|someone"] });
  await page.waitForSelector("[data-cidrio-notice]", { state: "hidden", timeout: 10_000 });

  assert.equal((await phone("/marks", null, "000000")).status, 401);
  assert.deepEqual(errors, []);
  console.log("All checks passed.");
} finally {
  await browser.close();
  helper.kill();
  site.close();
  rmSync(marksFile, { force: true });
}
