// Cidrio helper: passes messages between your iPhone and the Cider plugin.
// Runs on the computer with Cider. No packages needed, only Node.js 18+.
import { randomInt, timingSafeEqual } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { networkInterfaces } from "node:os";
import { fileURLToPath } from "node:url";

const port = Number(process.env.CIDRIO_PORT ?? 10790);
const codeFile = fileURLToPath(new URL("./code.txt", import.meta.url));

function loadCode() {
  try {
    const saved = readFileSync(codeFile, "utf8").trim();
    if (/^\d{6}$/.test(saved)) return saved;
  } catch {}
  const code = String(randomInt(1_000_000)).padStart(6, "0");
  writeFileSync(codeFile, code);
  return code;
}
const code = process.env.CIDRIO_CODE ?? loadCode();

let inbox = [];           // messages waiting to be typed into Sid
let state = { sid: "closed", note: "", blocks: [] };
let revision = 1;
let pluginSeen = 0;
let failures = [];        // times of wrong codes, to stop guessing
const waiting = { inbox: new Set(), state: new Set() };

const wake = (kind) => { for (const done of [...waiting[kind]]) done(); };
const wait = (kind, response, ms) => new Promise((resolve) => {
  const done = () => { clearTimeout(timer); waiting[kind].delete(done); resolve(); };
  const timer = setTimeout(done, ms);
  waiting[kind].add(done);
  response.on("close", done);
});

// Only the local network: home Wi-Fi ranges and this computer itself.
const isLocal = (address = "") =>
  /^(::1|127\.|10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|169\.254\.|f[cd]|fe80)/i.test(address.replace(/^::ffff:/, ""));
const isThisComputer = (address = "") => /^(::1|127\.)/.test(address.replace(/^::ffff:/, ""));

function authorised(given = "") {
  const now = Date.now();
  failures = failures.filter((time) => now - time < 60_000);
  if (failures.length >= 10) return false;
  const a = Buffer.from(String(given));
  const b = Buffer.from(code);
  if (a.length === b.length && timingSafeEqual(a, b)) return true;
  failures.push(now);
  return false;
}

async function body(request) {
  let text = "";
  for await (const chunk of request) {
    text += chunk;
    if (text.length > 600_000) throw new Error("too big");
  }
  return JSON.parse(text);
}

function reply(response, status, value) {
  if (response.writableEnded || response.destroyed) return;
  response.writeHead(status, { "Content-Type": "application/json", "Access-Control-Allow-Origin": "*" });
  response.end(JSON.stringify(value));
}

async function handle(request, response) {
  const address = request.socket.remoteAddress;
  if (!isLocal(address)) return reply(response, 403, {});
  if (request.method === "OPTIONS") {
    response.writeHead(204, {
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Methods": "GET, POST",
      "Access-Control-Allow-Headers": "Content-Type, X-Cidrio-Code",
      "Access-Control-Allow-Private-Network": "true",
    });
    return response.end();
  }
  if (!authorised(request.headers["x-cidrio-code"])) return reply(response, 401, {});

  const url = new URL(request.url, "http://helper");
  const route = `${request.method} ${url.pathname}`;
  if (url.pathname.startsWith("/plugin/") && !isThisComputer(address)) return reply(response, 403, {});

  if (route === "POST /app/send") {
    const text = String((await body(request)).text ?? "").trim().slice(0, 2000);
    if (!text) return reply(response, 400, {});
    if (Date.now() - pluginSeen > 15_000) return reply(response, 503, {});
    inbox = [...inbox, { text, at: Date.now() }].slice(-10);
    wake("inbox");
    return reply(response, 200, {});
  }

  if (route === "GET /app/state") {
    if (Number(url.searchParams.get("since")) === revision) await wait("state", response, 8_000);
    return reply(response, 200, { revision, plugin: Date.now() - pluginSeen < 15_000, ...state });
  }

  if (route === "GET /plugin/inbox") {
    if (!inbox.length) await wait("inbox", response, 25_000);
    if (response.destroyed) return;
    // Anything older than a minute is dropped, so it isn't typed out of the blue.
    const messages = inbox.filter((m) => Date.now() - m.at < 60_000).map((m) => m.text);
    inbox = [];
    return reply(response, 200, { messages });
  }

  if (route === "POST /plugin/state") {
    const next = await body(request);
    const cameBack = Date.now() - pluginSeen >= 15_000;
    pluginSeen = Date.now();
    const value = {
      sid: String(next.sid),
      note: String(next.note ?? ""),
      // Keep the last conversation on screen while Sid is closed.
      blocks: Array.isArray(next.blocks) ? next.blocks.map(String) : state.blocks,
    };
    if (cameBack || JSON.stringify(value) !== JSON.stringify(state)) {
      state = value;
      revision++;
      wake("state");
    }
    return reply(response, 200, {});
  }
  return reply(response, 404, {});
}

createServer((request, response) => {
  handle(request, response).catch(() => reply(response, 400, {}));
}).listen(port, "0.0.0.0", () => {
  const addresses = Object.values(networkInterfaces()).flat()
    .filter((i) => i && i.family === "IPv4" && !i.internal).map((i) => i.address);
  console.log(`Cidrio helper is running.\n\n  Code:    ${code}\n  Address: ${addresses.join(" or ")} (port ${port})\n\nLeave this window open. Close it to stop.`);
});
