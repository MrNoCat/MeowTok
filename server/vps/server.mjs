// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// SkyTok server on our own VPS (0.91, owner 2026-11-15: Cloudflare KV hit its daily read limit, the feed and
// the badges went down). The two Cloudflare Workers run here UNCHANGED (../releases-worker, ../badges-worker):
// this file gives them what the Workers runtime gave — a KV namespace (here: files on disk, atomic writes),
// secrets (environment), ctx.waitUntil, FixedLengthStream — and routes requests between them by path
// (their paths do not overlap). Big files (files/*, tiktok/*) are streamed straight from disk with Range support.
// Behind Caddy (TLS) and Cloudflare (proxy). Data: $SKYTOK_DATA/{releases,badges}/<kv key>.
import http from "node:http";
import fs from "node:fs";
import fsp from "node:fs/promises";
import path from "node:path";
import { Readable } from "node:stream";

const DATA = process.env.SKYTOK_DATA || "/var/lib/skytok";
const PORT = Number(process.env.PORT || 8787);

// FixedLengthStream (Workers): an identity stream that knows its length; the length becomes Content-Length.
globalThis.FixedLengthStream = class FixedLengthStream extends TransformStream {
  constructor(length) { super(); this.expectedLength = length; }
};

// ---- KV namespace on disk -------------------------------------------------------------------------------
function safeKey(key) {
  const k = String(key);
  if (!k || k.includes("\0") || k.split("/").some((p) => p === ".." || p === "." || p === "")) throw new Error("bad key");
  return k;
}
class DiskKV {
  constructor(dir) { this.dir = dir; fs.mkdirSync(dir, { recursive: true }); }
  file(key) { return path.join(this.dir, safeKey(key)); }
  async get(key, type) {
    const f = this.file(key);
    try {
      if (type === "stream") { await fsp.access(f); return Readable.toWeb(fs.createReadStream(f)); }
      const buf = await fsp.readFile(f);
      if (type === "arrayBuffer") return buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength);
      if (type === "json") return JSON.parse(buf.toString("utf8"));
      return buf.toString("utf8");
    } catch (e) {
      if (e.code === "ENOENT" || e.code === "EISDIR") return null;
      throw e;
    }
  }
  async put(key, value) {
    const f = this.file(key);
    await fsp.mkdir(path.dirname(f), { recursive: true });
    const tmp = `${f}.tmp-${process.pid}-${Date.now()}`;
    const data = typeof value === "string" ? value
      : value instanceof ArrayBuffer ? Buffer.from(value)
      : ArrayBuffer.isView(value) ? Buffer.from(value.buffer, value.byteOffset, value.byteLength)
      : Buffer.from(await new Response(value).arrayBuffer());
    await fsp.writeFile(tmp, data);
    await fsp.rename(tmp, f);
  }
  async delete(key) { await fsp.rm(this.file(key), { force: true }); }
  async list({ prefix = "" } = {}) {
    const keys = [];
    const walk = async (rel) => {
      let ents;
      try { ents = await fsp.readdir(path.join(this.dir, rel), { withFileTypes: true }); } catch { return; }
      for (const e of ents) {
        const k = rel ? `${rel}/${e.name}` : e.name;
        if (e.name.includes(".tmp-")) continue;
        if (e.isDirectory()) await walk(k);
        else if (k.startsWith(prefix)) keys.push({ name: k });
      }
    };
    await walk("");
    keys.sort((a, b) => a.name.localeCompare(b.name));
    return { keys, list_complete: true, cursor: undefined };
  }
}

const RELEASES = new DiskKV(path.join(DATA, "releases"));
const BADGES = new DiskKV(path.join(DATA, "badges"));
const releasesEnv = { RELEASES, ADMIN_TOKEN_SHA256: process.env.ADMIN_TOKEN_SHA256 || "" };
const badgesEnv = { BADGES, WRITE_TOKENS: process.env.WRITE_TOKENS || "" };

const releasesWorker = (await import(process.env.RELEASES_WORKER || "../releases-worker/worker.js")).default;
// 1.2.5: scheduled promotes (beta → public at a date the owner picked in the patcher).
const { runSchedule } = await import(process.env.RELEASES_BETA || "../releases-worker/beta.js");
setInterval(() => runSchedule(releasesEnv, process.env.PUBLIC_BASE || "https://skytok.site"), 30 * 1000).unref();
const badgesWorker = (await import(process.env.BADGES_WORKER || "../badges-worker/worker.js")).default;
// 2.1.21: Sky Patcher accounts (login through the SkyTok mod), the product catalog, reviews, Telegram linking.
const ACCOUNTS = new DiskKV(path.join(DATA, "accounts"));
const accountsEnv = { ACCOUNTS, BADGES, WRITE_TOKENS: process.env.WRITE_TOKENS || "" };
const accounts = await import(process.env.ACCOUNTS_MODULE || "./accounts.mjs");
const accountsHooks = {};
// 2.1.43: the beta channel goes by the account (supporter / developer / owner, verified), not by tester tokens.
releasesEnv.ACCOUNT_ROLES = true;
setInterval(() => accounts.sweep(accountsEnv).catch((e) => console.error("accounts sweep:", e)), 5 * 60 * 1000).unref();

const isBadgesPath = (p) =>
  p === "/badges.json" || p === "/me.json" || p === "/rec.json" || p === "/rebind.json" || p === "/verify.json" ||
  /^\/verify\/\d{1,30}(\/check)?$/.test(p) ||
  /^\/(me|sec|rec)\/\d{1,30}$/.test(p) || /^\/rebind\/\d{1,30}(\/ok)?$/.test(p) || /^\/img\/[A-Za-z0-9_-]{1,64}\.png$/.test(p);

// ---- static big files straight from disk ----------------------------------------------------------------
const TYPES = { zip: "application/zip", ipa: "application/octet-stream", ttf: "font/ttf", otf: "font/otf" };
function staticFile(p) {
  let m = p.match(/^\/files\/([A-Za-z0-9._-]+\.(zip|ipa|ttf|otf))$/);
  if (m) return { file: RELEASES.file(`files/${m[1]}`), name: m[1], type: TYPES[m[2]] };
  m = p.match(/^\/tiktok\/(TikTok-[A-Za-z0-9._-]+\.ipa)$/);
  if (m) return { file: path.join(DATA, "tiktok", m[1]), name: m[1], type: TYPES.ipa };
  return null;
}
async function sendStatic(req, res, s) {
  let st;
  try { st = await fsp.stat(s.file); } catch { return false; }
  if (!st.isFile()) return false;
  const headers = {
    "content-type": s.type, "accept-ranges": "bytes",
    "cache-control": "public, max-age=86400",
    "content-disposition": `attachment; filename="${s.name}"`,
    "last-modified": st.mtime.toUTCString(),
  };
  let start = 0, end = st.size - 1, status = 200;
  const r = /^bytes=(\d*)-(\d*)$/.exec(req.headers.range || "");
  if (r && (r[1] || r[2])) {
    if (r[1]) { start = Number(r[1]); if (r[2]) end = Math.min(Number(r[2]), end); }
    else { start = Math.max(0, st.size - Number(r[2])); }
    if (start > end || start >= st.size) {
      res.writeHead(416, { "content-range": `bytes */${st.size}` }); res.end(); return true;
    }
    status = 206; headers["content-range"] = `bytes ${start}-${end}/${st.size}`;
  }
  headers["content-length"] = String(end - start + 1);
  res.writeHead(status, headers);
  if (req.method === "HEAD") { res.end(); return true; }
  fs.createReadStream(s.file, { start, end }).pipe(res);
  return true;
}

// ---- one stable link to the newest Sky Patcher (owner 2026-11-22: «единая ссылка, всегда новая версия») -------
// GET /patcher, /patcher.ipa, /patcher/latest → 302 to /files/SkytokPatcher-<newest>.ipa (never cached, so the
// link always lands on the newest public build; the versioned file itself stays cacheable). /patcher.json → info.
const PATCHER_LINKS = new Set(["/patcher", "/patcher/", "/patcher.ipa", "/patcher/latest", "/patcher/latest.ipa"]);
function semverKey(v) { return v.split(".").map((x) => Number(x) || 0); }
function cmpVer(a, b) {
  const x = semverKey(a), y = semverKey(b);
  for (let i = 0; i < Math.max(x.length, y.length); i++) { const d = (x[i] || 0) - (y[i] || 0); if (d) return d; }
  return 0;
}
async function newestPatcher() {
  let names = [];
  try { names = await fsp.readdir(RELEASES.file("files")); } catch { return null; }
  let best = null;
  for (const n of names) {
    const m = /^SkytokPatcher-(\d+(?:\.\d+){1,3})\.ipa$/.exec(n);
    if (m && (!best || cmpVer(m[1], best.version) > 0)) best = { name: n, version: m[1] };
  }
  if (!best) return null;
  const st = await fsp.stat(RELEASES.file(`files/${best.name}`)).catch(() => null);
  return st && st.isFile() ? { ...best, size: st.size } : null;
}
async function sendPatcherLink(req, res, p) {
  const best = await newestPatcher();
  if (!best) { res.writeHead(404, { "content-type": "text/plain", "cache-control": "no-store" }); res.end("no patcher"); return; }
  if (p === "/patcher.json") {
    const body = JSON.stringify({ version: best.version, name: best.name, size: best.size, url: `/files/${best.name}` });
    res.writeHead(200, { "content-type": "application/json", "cache-control": "no-store" });
    res.end(req.method === "HEAD" ? undefined : body);
    return;
  }
  res.writeHead(302, { location: `/files/${best.name}`, "cache-control": "no-store" });
  res.end();
}

// ---- 2.1.8: abuse limits and an audit log (security report: «практически нет защиты от спама запросами и нормального
// логирования действий API») ---------------------------------------------------------------------------------
// The origin only takes Cloudflare's addresses (Caddy), so CF-Connecting-IP is the real client.
function clientIP(req) {
  const cf = req.headers["cf-connecting-ip"];
  if (cf) return String(cf).trim();
  const xf = req.headers["x-forwarded-for"];
  return xf ? String(xf).split(",")[0].trim() : (req.socket.remoteAddress || "?");
}
// Token buckets per address and kind: [capacity, refill per second].
const LIMITS = { write: [20, 20 / 60], api: [240, 4], authfail: [10, 10 / 600] };
const buckets = new Map();   // `${kind}|${ip}` -> {tokens, at}
function take(kind, ip, n = 1) {
  const [cap, rate] = LIMITS[kind];
  const k = kind + "|" + ip, now = Date.now() / 1000;
  const b = buckets.get(k) || { tokens: cap, at: now };
  b.tokens = Math.min(cap, b.tokens + (now - b.at) * rate);
  b.at = now;
  const ok = b.tokens >= n;
  if (ok) b.tokens -= n;
  buckets.set(k, b);
  return ok;
}
function peek(kind, ip) {
  const [cap, rate] = LIMITS[kind];
  const b = buckets.get(kind + "|" + ip);
  if (!b) return cap;
  return Math.min(cap, b.tokens + (Date.now() / 1000 - b.at) * rate);
}
setInterval(() => {   // forget idle addresses
  const now = Date.now() / 1000;
  for (const [k, b] of buckets) if (now - b.at > 3600) buckets.delete(k);
}, 600_000).unref();
const LOG_DIR = path.join(DATA, "logs");
fs.mkdirSync(LOG_DIR, { recursive: true });
const LOG = path.join(LOG_DIR, "api.log");
function audit(entry) {
  try {
    const st = fs.statSync(LOG, { throwIfNoEntry: false });
    if (st && st.size > 20 * 1024 * 1024) fs.renameSync(LOG, LOG + ".1");
    fs.appendFileSync(LOG, JSON.stringify({ t: new Date().toISOString(), ...entry }) + "\n", { mode: 0o600 });
  } catch (e) { console.error("audit:", e.message); }
}
function tooMany(res, seconds) {
  res.writeHead(429, { "content-type": "application/json", "retry-after": String(seconds), "cache-control": "no-store" });
  res.end(JSON.stringify({ error: "too_many_requests" }));
}

// ---- Node <-> Fetch API ----------------------------------------------------------------------------------
async function toRequest(req, maxBody = 8 * 1024 * 1024) {
  const proto = (req.headers["x-forwarded-proto"] || "https").split(",")[0].trim();
  const host = req.headers["x-forwarded-host"] || req.headers.host || "localhost";
  const url = `${proto}://${host}${req.url}`;
  const headers = new Headers();
  for (const [k, v] of Object.entries(req.headers)) if (v !== undefined) headers.set(k, Array.isArray(v) ? v.join(", ") : v);
  const init = { method: req.method, headers };
  if (req.method !== "GET" && req.method !== "HEAD") {
    const chunks = [];
    let size = 0;
    for await (const c of req) { size += c.length; if (size > maxBody) throw Object.assign(new Error("too large"), { status: 413 }); chunks.push(c); }
    init.body = Buffer.concat(chunks);
  }
  return new Request(url, init);
}
async function sendResponse(res, response, method) {
  const headers = {};
  response.headers.forEach((v, k) => { headers[k] = v; });
  const body = response.body;
  if (body && body.expectedLength !== undefined) headers["content-length"] = String(body.expectedLength);
  res.writeHead(response.status, headers);
  if (!body || method === "HEAD") { res.end(); return; }
  Readable.fromWeb(body).pipe(res);
}

const SITE_DIR = path.join(path.dirname(new URL(import.meta.url).pathname), "site");
const SITE_FILES = new Map([
  ["/site/index.html", "text/html; charset=utf-8"],
  ["/site/style.css", "text/css; charset=utf-8"],
  ["/site/app.js", "text/javascript; charset=utf-8"],
  ["/site/logo.png", "image/png"],
]);
const SITE_HEADERS = {
  "content-security-policy": "default-src 'none'; img-src 'self'; style-src 'self'; script-src 'self'; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
  "x-content-type-options": "nosniff",
  "referrer-policy": "no-referrer",
  "cache-control": "public, max-age=300",
};
async function sendSite(req, res, p) {
  const type = SITE_FILES.get(p);
  let body;
  try { body = await fsp.readFile(path.join(SITE_DIR, path.basename(p))); } catch { body = null; }
  if (!type || !body) { res.writeHead(404, { "content-type": "text/plain" }); res.end("not found"); return; }
  res.writeHead(200, { ...SITE_HEADERS, "content-type": type, "content-length": String(body.length) });
  res.end(req.method === "HEAD" ? undefined : body);
}

const server = http.createServer(async (req, res) => {
  const ip = clientIP(req);
  const write = req.method !== "GET" && req.method !== "HEAD" && req.method !== "OPTIONS";
  let local = false;
  let p = "/";
  try {
    p = new URL(req.url, "http://x").pathname;
    // 2.1.19 (owner: «сделай сайт инфо на skytok.site: кнопка скачать новейший патчер, тгк, гит»): the domain root is a
    // small static page (server/vps/site). Only these four files are served from there; every API path stays as it was.
    if ((req.method === "GET" || req.method === "HEAD") && (p === "/" || SITE_FILES.has(p))) {
      await sendSite(req, res, p === "/" ? "/site/index.html" : p);
      return;
    }
    const big = (req.method === "GET" || req.method === "HEAD") && (p.startsWith("/files/") || p.startsWith("/tiktok/"));
    // The Telegram bot and other services on this machine come from localhost: no limits for them.
    local = !req.headers["cf-connecting-ip"] && /^(127\.|::1$|::ffff:127\.)/.test(req.socket.remoteAddress || "");
    if (!local) {
      if (!big && !take("api", ip)) { audit({ ip, m: req.method, p, s: 429 }); return tooMany(res, 30); }
      if (write && !take("write", ip)) { audit({ ip, m: req.method, p, s: 429 }); return tooMany(res, 60); }
      // A run of refused tokens / devices from one address (guessing a beta or admin token) is cut off for a while —
      // only for requests that carry a token or a device id, so others behind the same address keep reading.
      const authed = !!(req.headers.authorization || req.headers["x-skytok-device"]);
      if (authed && peek("authfail", ip) < 1) { audit({ ip, m: req.method, p, s: 429, why: "authfail" }); return tooMany(res, 600); }
    }
    if ((req.method === "GET" || req.method === "HEAD") && (PATCHER_LINKS.has(p) || p === "/patcher.json")) {
      await sendPatcherLink(req, res, p);
      return;
    }
    if (req.method === "GET" || req.method === "HEAD") {
      const s = staticFile(p);
      if (s && await sendStatic(req, res, s)) return;
    }
    // 2.1.21: the way back from Telegram (the bot's «Вернуться в Sky Patcher» button: Telegram buttons take only https).
    if ((req.method === "GET" || req.method === "HEAD") && p === "/open/patcher") {
      const to = /^[a-z-]{1,20}$/.test(new URL(req.url, "http://x").searchParams.get("to") || "") ? new URL(req.url, "http://x").searchParams.get("to") : "account";
      const target = `skytokpatcher://${to}`;
      const html = `<!doctype html><html lang="ru"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta http-equiv="refresh" content="0;url=${target}"><title>Sky Patcher</title><link rel="stylesheet" href="/site/style.css"></head><body><main><section class="hero"><img class="logo" src="/site/logo.png" width="96" height="96" alt=""><h1>Sky Patcher</h1><a class="primary" href="${target}">Открыть Sky Patcher</a></section></main></body></html>`;
      res.writeHead(200, { ...SITE_HEADERS, "cache-control": "no-store", "content-type": "text/html; charset=utf-8" });
      res.end(req.method === "HEAD" ? undefined : html);
      return;
    }
    if (accounts.isAccountsPath(p)) {
      const request = await toRequest(req, 512 * 1024);
      const response = await accounts.handle(request, accountsEnv, { local, ...accountsHooks });
      if (!local && (response.status === 401 || response.status === 403) && p.startsWith("/account/bot/")) take("authfail", ip);
      if (write || response.status >= 500) audit({ ip, m: req.method, p: p.replace(/[a-z0-9]{16}$/, "…"), s: response.status, ua: String(req.headers["user-agent"] || "").slice(0, 80) });
      await sendResponse(res, response, req.method);
      return;
    }
    // 2.1.43: /beta/* with a Sky Patcher session — the role comes from accounts.mjs (badges + verification), never from
    // the client: any x-skytok-account-* header it sent is dropped first.
    if (p.startsWith("/beta/")) {
      for (const h of Object.keys(req.headers)) if (h.startsWith("x-skytok-account-")) delete req.headers[h];
      const sess = req.headers["x-skytok-session"];
      if (sess) {
        const who = await accounts.betaIdentity(String(sess), accountsEnv);
        if (who.error) req.headers["x-skytok-account-error"] = who.error;
        else { req.headers["x-skytok-account-role"] = who.role; req.headers["x-skytok-account-name"] = who.name; req.headers["x-skytok-account-uid"] = who.uid; }
      }
    }
    const request = await toRequest(req, isBadgesPath(p) ? 1024 * 1024 : 8 * 1024 * 1024);
    const waits = [];
    const ctx = { waitUntil: (pr) => waits.push(Promise.resolve(pr).catch((e) => console.error("waitUntil:", e))) };
    const response = isBadgesPath(p)
      ? await badgesWorker.fetch(request, badgesEnv, ctx)
      : await releasesWorker.fetch(request, releasesEnv, ctx);
    if (!local && (response.status === 401 || response.status === 403)) take("authfail", ip);
    if (write || response.status === 401 || response.status === 403 || response.status === 412 || response.status >= 500)
      audit({ ip, m: req.method, p, s: response.status, ua: String(req.headers["user-agent"] || "").slice(0, 80) });
    await sendResponse(res, response, req.method);
  } catch (e) {
    audit({ ip, m: req.method, p, s: e.status || 500, err: String(e.message || e).slice(0, 120) });
    console.error(req.method, req.url, e);
    if (!res.headersSent) res.writeHead(e.status || 500, { "content-type": "text/plain" });
    res.end(e.status === 413 ? "too large" : "server error");
  }
});
server.requestTimeout = 0;   // big downloads
server.listen(PORT, "127.0.0.1", () => console.log(`skytok server on 127.0.0.1:${PORT}, data ${DATA}`));
