// Cidrio helper: shares the AI DJ's marks between your iPhone and Cider.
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

const marksFile = fileURLToPath(new URL("./marks.json", import.meta.url));
let marks = [];           // songs the AI DJ picked, shared by phone and Cider
try { marks = JSON.parse(readFileSync(marksFile, "utf8")).filter((m) => typeof m === "string"); } catch {}
let revision = Date.now(); // new on every start, so both sides read the list again
let pluginSeen = 0;
let failures = [];        // times of wrong codes, to stop guessing

const strings = (value) => (Array.isArray(value) ? value.filter((v) => typeof v === "string" && v.length < 400) : []);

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
      "Access-Control-Allow-Headers": "Content-Type, X-Cidrio-Code, X-Cidrio-From",
      "Access-Control-Allow-Private-Network": "true",
    });
    return response.end();
  }
  if (!authorised(request.headers["x-cidrio-code"])) return reply(response, 401, {});

  const url = new URL(request.url, "http://helper");
  const route = `${request.method} ${url.pathname}`;
  // The plugin is the one caller on this computer that says who it is.
  if (request.headers["x-cidrio-from"] === "plugin" && isThisComputer(address)) pluginSeen = Date.now();
  const plugin = Date.now() - pluginSeen < 15_000;

  if (route === "GET /marks") {
    const changed = Number(url.searchParams.get("since")) !== revision;
    return reply(response, 200, { revision, plugin, ...(changed && { marks }) });
  }

  if (route === "POST /marks") {
    const change = await body(request);
    const add = new Set(strings(change.add));
    const remove = new Set(strings(change.remove));
    marks = [...marks.filter((m) => !add.has(m) && !remove.has(m)), ...add].slice(-600);
    revision++;
    try { writeFileSync(marksFile, JSON.stringify(marks)); } catch {}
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
