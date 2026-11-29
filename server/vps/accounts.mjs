// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Sky Patcher accounts, product catalog and reviews (2.1.21, owner 24.11: «войти в свой тик ток аккаунт через скайток …
// там твой ник, аватарка, и значки/градиенты ника … отзывы продуктам … один аккаунт — один отзыв»; «привязка телеграма …
// я могу в бота ввести юзернейм телеграм и выдать бета-тест»).
//
// Login (the account is the TikTok account the SkyTok mod is logged in with; the mod says who it is, the same trust as
// me.json of the badge server, where the owner chose «если ты на аккаунте в TikTok, ты с ним что угодно делать можешь»):
//   1. patcher  POST /account/login/start   {h: sha256hex(secret)}          → {code}
//   2. patcher opens skytok://patcher-login?code=<code>; the mod asks «Войти в Sky Patcher как @handle?»
//   3. mod      POST /account/login/confirm {code, uid, handle, nick, avatar} → {ok}; then opens skytokpatcher://login?code=
//   4. patcher  POST /account/login/claim   {code, secret}                  → {session, user} (202 {pending} until 3)
//   The secret never leaves the patcher, so whoever sees the code in a URL cannot take the session.
// Session: Authorization: Bearer <session> (only sha256 stored).
//   GET  /account/me                    {user, owner, beta: "admin"|"tester"|null, verified}
//   POST /account/settings              {hideTg}
//   POST /account/logout
//   POST /account/tg/start              → {url} https://t.me/<bot>?start=link_<code>
//   DELETE /account/tg                  unlink Telegram
// Mod (no session, like me.json):
//   POST /account/refresh               {uid, handle, nick, avatar?}  updates an existing account's profile
//   POST /account/tg/visibility         {uid, hidden}                 «скрыть кнопку Telegram» from the mod's settings
//   POST /account/beta-check            {uid} + x-skytok-verify       a beta build asks whether its account has the beta
// Beta (2.1.43): login/confirm also takes "verify" (the mod's verification token); the session keeps its hash. The beta
// channel (/beta/*) takes the session in X-Skytok-Session: server.mjs asks betaIdentity() and passes the role on.
// Public:
//   GET  /products.json                 catalog with ratings
//   GET  /reviews/<product>.json        {summary:{avg,count,dist}, items:[…]}
//   POST /reviews/<product>             session: {stars 1–5, text} one per account (a second post edits it)
//   DELETE /reviews/<product>[?uid=]    session: own review; the owner may remove anyone's
//   GET  /u/<uid>.json                  public profile {uid, handle, nick, avatar, style, tg}
//   GET  /tg.json                       {uid: tg username} of accounts that show their Telegram (the mod's profile button)
//   GET  /account/avatar/<file>
// Telegram bot (localhost + a badge server WRITE_TOKEN):
//   GET  /account/bot/tglink/<code>     {uid, handle, nick}
//   POST /account/bot/tglink/<code>     {tg_id, tg_username, tg_name}     links (one Telegram ↔ one account)
//   POST /account/bot/unlink            {tg_username | tg_id}
import fsp from "node:fs/promises";

const JSON_HEADERS = { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" };
const json = (obj, status = 200) => new Response(JSON.stringify(obj), { status, headers: JSON_HEADERS });

const LOGIN_TTL = 10 * 60 * 1000;
const TGLINK_TTL = 15 * 60 * 1000;
const AVATAR_MAX = 120 * 1024;
const REVIEW_MAX = 1000;
const BOT_USERNAME = process.env.TELEGRAM_BOT_USERNAME || "SkyTok_Robot";

async function sha256(text) {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
function code(n = 16) {
  const abc = "abcdefghijkmnpqrstuvwxyz23456789";
  return [...crypto.getRandomValues(new Uint8Array(n))].map((b) => abc[b % abc.length]).join("");
}
const CODE_RE = /^[a-z0-9]{16}$/;
const UID_RE = /^\d{1,30}$/;
const HANDLE_RE = /^[a-z0-9._]{1,40}$/;
const PRODUCT_RE = /^[a-z0-9-]{1,32}$/;
const INVISIBLE = /[\p{Cc}\p{Co}\p{Cn}ᅟᅠㅤﾠ⠀​-‏‪-‮⁠-⁤﻿]/gu;
const clean = (s, max) => String(s ?? "").normalize("NFC").replace(INVISIBLE, "").trim().slice(0, max);
const cleanText = (s, max) => String(s ?? "").normalize("NFC").replace(/\r\n?/g, "\n")
  .replace(/[\p{Co}\p{Cn}ᅟᅠㅤﾠ⠀​-‏‪-‮⁠-⁤﻿]/gu, "")
  .replace(/[\u0000-\u0009\u000B-\u001F\u007F]/g, "").replace(/\n{3,}/g, "\n\n").trim().slice(0, max);

function tokenOK(request, env) {
  const given = (request.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  if (!given) return false;
  return String(env.WRITE_TOKENS || "").split(",").map((t) => t.trim()).filter(Boolean)
    .some((t) => t.length === given.length && [...t].reduce((a, c, i) => a | (c.charCodeAt(0) ^ given.charCodeAt(i)), 0) === 0);
}

// Every write goes through one queue (reviews and the tg index are single documents).
let chain = Promise.resolve();
const serialized = (fn) => { const run = chain.then(fn, fn); chain = run.catch(() => {}); return run; };

// ---- badges → the patcher's look of a nickname (the mod's rules, src/Features/Badges/CLDRegistry.m styleForUID) -------
const CATALOG = {
  owner: ["Owner", "crown.fill", 0xFFD65A, 0xF0932B],
  developer: ["Developer", "chevron.left.forwardslash.chevron.right", 0x34D399, 0x0EA5E9],
  supporter: ["Supporter", "heart.fill", 0xFF7EB3, 0xC084FC],
  old: ["Олд", "hourglass", 0x60A5FA, 0x6366F1],
  bughunter: ["Bug Hunter", "ladybug.fill", 0xFB923C, 0xEF4444],
  manager: ["Менеджер", "checkmark.shield.fill", 0x5EEAD4, 0x3B82F6],
  helper: ["Помощь в разработке", "gearshape.fill", 0xD6DEFF, 0x7C83E8],
  idea: ["Фишка-дел", "lightbulb.fill", 0xFDE68A, 0xF59E0B],
  media: ["Медийка", "megaphone.fill", 0xFF6A88, 0xFFB45E],
  friend: ["Друг", "person.2.fill", 0x86EFAC, 0x22C55E],
  sweet: ["Сладость", "birthday.cake.fill", 0xFBCFE8, 0xF472B6],
  zhyrny: ["Жырный СкайТокер", "fork.knife.circle.fill", 0xFFD166, 0xF97316],
};
const ORDER = ["owner", "developer", "supporter", "old", "bughunter", "manager", "helper", "idea", "media", "friend", "sweet", "zhyrny"];
const PRIVILEGED = new Set(["owner", "developer", "friend", "sweet", "zhyrny"]);
const hex = (n) => "#" + n.toString(16).toUpperCase().padStart(6, "0");
const parseHex = (s) => (/^#[0-9A-Fa-f]{6}$/.test(String(s || "")) ? parseInt(String(s).slice(1), 16) : null);

let badgeCache = { at: 0, badges: {}, me: {} };
async function badgeDocs(env) {
  if (Date.now() - badgeCache.at < 20 * 1000) return badgeCache;
  const read = async (k) => { try { return JSON.parse((await env.BADGES.get(k)) || "{}"); } catch { return {}; } };
  badgeCache = { at: Date.now(), badges: await read("badges"), me: await read("me") };
  return badgeCache;
}

function styleFor(uid, docs) {
  const owner = String(docs.badges._owner || "");
  const e = docs.badges[uid];
  const me = docs.me[uid] || {};
  const list = [];
  if (e && Array.isArray(e.badges)) {
    const grants = e.grants || {};
    for (const raw of e.badges) {
      const bid = raw === "beta" ? "developer" : raw === "early" ? "old" : String(raw);
      if (bid === "tester") continue;
      const custom = bid.startsWith("c") && !CATALOG[bid];
      // A privileged grant counts only from the owner uid of the file, as in the mod.
      if ((PRIVILEGED.has(bid) || custom) && bid !== "owner" && String(grants[bid]?.by || "") !== owner) continue;
      if (bid === "owner" && uid !== owner) continue;
      const at = Number(grants[bid]?.at) || 0;
      if (custom) {
        const c = { ...((e.custom || {})[bid] || {}), ...((me.custom || {})[bid] || {}) };
        const g = Array.isArray(c.grad) && c.grad.length === 2 ? c.grad.map(parseHex) : null;
        const c1 = g && g[0] !== null ? g[0] : 0xB6E4FC, c2 = g && g[1] !== null ? g[1] : 0x6F9FF4;
        list.push({ id: bid, title: clean(c.title, 32) || "SkyTok", symbol: "seal.fill", c: [hex(c1), hex(c2)],
                    img: typeof c.img === "string" && c.img.startsWith("/img/") ? c.img : undefined, at });
      } else if (CATALOG[bid]) {
        const [title, symbol, c1, c2] = CATALOG[bid];
        // 2.1.29: the creator picks the colours of his own badge (me.json "ownerGrad").
        const og = bid === "owner" && Array.isArray(me.ownerGrad) && me.ownerGrad.length === 2 ? me.ownerGrad.map(parseHex) : null;
        const c = og && og[0] !== null && og[1] !== null ? [hex(og[0]), hex(og[1])] : [hex(c1), hex(c2)];
        list.push({ id: bid, title, symbol, c, at });
      }
    }
  }
  const seen = new Set();
  let badges = list.filter((b) => (seen.has(b.id) ? false : seen.add(b.id)));
  badges.sort((a, b) => {
    const ia = ORDER.indexOf(a.id), ib = ORDER.indexOf(b.id);
    return (ia < 0 ? 99 : ia) - (ib < 0 ? 99 : ib);
  });
  const order = Array.isArray(me.order) ? me.order.map(String) : null;
  if (order && order.length) {
    badges.sort((a, b) => {
      const ia = order.indexOf(a.id), ib = order.indexOf(b.id);
      return (ia < 0 ? 999 : ia) - (ib < 0 ? 999 : ib);
    });
    if (order.includes("_v")) badges = badges.filter((b) => order.includes(b.id));
  }
  // Nick, as the mod shows it to its owner (CLDRegistry styleForUID, «mine»): the gradient of the badge they picked in
  // the mod (me.json "gp", 2.1.30), else of the badge granted last; gradient off ("grad": false) = no gradient, then
  // their own plain colour if they set one.
  let nick = null;
  const gradOff = me.grad === false;
  if (!gradOff) {
    const picked = typeof me.gp === "string" && me.gp ? list.find((b) => b.id === me.gp) : null;
    const newest = list.reduce((n, b) => (!n || b.at >= n.at ? b : n), null);
    const g = picked || newest;
    if (g) nick = g.c;
  }
  const color = parseHex(me.color);
  if (color !== null && !nick) nick = [hex(color), hex(color)];
  return { nick, badges: badges.map(({ at, ...b }) => b) };
}

// ---- beta access (2.1.43, owner 27.11: «бета автоматически выдаётся всем, у кого есть саппорт … также у бейджей
// разработчик/овнер … каждый заход проверяет»). The badges come from badges.json (only admins with a write token change
// it); a developer badge counts only as the owner's grant, like in the mod; the owner is the file's "_owner" uid.
function roleFor(uid, docs) {
  const owner = String(docs.badges._owner || "");
  if (uid && uid === owner) return "admin";
  const e = docs.badges[uid];
  const list = e && Array.isArray(e.badges) ? e.badges.map(String) : [];
  const grants = (e && e.grants) || {};
  if ((list.includes("developer") || list.includes("beta")) && String(grants.developer?.by || grants.beta?.by || "") === owner) return "tester";
  if (list.includes("supporter")) return "tester";
  return null;
}

// sha256 of the account's verification token when the badge server knows it (vt:<uid>), else null.
async function verifyHash(env, uid, token) {
  const t = String(token || "").trim();
  if (!/^[0-9a-f]{64}$/.test(t) || !UID_RE.test(uid)) return null;
  const h = await sha256(t);
  return (await verifyKnown(env, uid, h)) ? h : null;
}
async function verifyKnown(env, uid, h) {
  if (!h) return false;
  let vt = null;
  try { vt = JSON.parse((await env.BADGES.get("vt:" + uid)) || "null"); } catch { vt = null; }
  return !!(vt && Array.isArray(vt.tokens) && vt.tokens.some((x) => x && x.h === h));
}

// Who may use the beta channel with this session: {role, uid, name} or {error}. server.mjs asks this for /beta/*.
export async function betaIdentity(sessionToken, env) {
  const t = String(sessionToken || "").trim();
  if (!/^[A-Za-z0-9_-]{32,80}$/.test(t)) return { error: "login_required" };
  const rec = await env.ACCOUNTS.get(`sessions/${await sha256(t)}`, "json");
  const u = rec ? await getUser(env, rec.uid) : null;
  if (!u) return { error: "login_required" };
  if (!(await verifyKnown(env, u.uid, rec.vh))) return { error: "verify_required" };
  badgeCache.at = 0;   // the badge list as it is now: a badge taken away closes the beta at once
  const role = roleFor(u.uid, await badgeDocs(env));
  if (!role) return { error: "no_support" };
  return { role, uid: u.uid, name: "@" + u.handle };
}

// ---- storage helpers -----------------------------------------------------------------------------------------------
const userKey = (uid) => `users/${uid}`;
async function getUser(env, uid) { return UID_RE.test(uid) ? env.ACCOUNTS.get(userKey(uid), "json") : null; }
async function putUser(env, u) { u.updated = new Date().toISOString(); await env.ACCOUNTS.put(userKey(u.uid), JSON.stringify(u)); }
async function readDoc(env, key) { try { return (await env.ACCOUNTS.get(key, "json")) || {}; } catch { return {}; } }

async function session(request, env) {
  const t = (request.headers.get("authorization") || "").replace(/^Bearer\s+/i, "").trim();
  if (!/^[A-Za-z0-9_-]{32,80}$/.test(t)) return null;
  const s = await env.ACCOUNTS.get(`sessions/${await sha256(t)}`, "json");
  if (!s) return null;
  const user = await getUser(env, s.uid);
  return user ? { user, rec: s, key: `sessions/${await sha256(t)}` } : null;
}

function publicUser(u, docs) {
  if (!u) return null;
  return {
    uid: u.uid, handle: u.handle, nick: u.nick || u.handle, avatar: u.avatar || null,
    style: styleFor(u.uid, docs),
    tg: u.tg && !u.hideTg ? u.tg.username || null : null,
  };
}
function privateUser(u, docs) {
  return { ...publicUser(u, docs), tg: u.tg ? { username: u.tg.username || null, name: u.tg.name || null } : null, hideTg: !!u.hideTg };
}

async function saveAvatar(env, uid, b64, old) {
  if (typeof b64 !== "string" || !b64) return old || null;
  let buf;
  try { buf = Buffer.from(b64, "base64"); } catch { return old || null; }
  if (!buf.length || buf.length > AVATAR_MAX) return old || null;
  const jpeg = buf[0] === 0xFF && buf[1] === 0xD8 && buf[2] === 0xFF;
  const png = buf.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]));
  if (!jpeg && !png) return old || null;
  const name = `${uid}-${Date.now()}.${jpeg ? "jpg" : "png"}`;
  await env.ACCOUNTS.put(`avatars/${name}`, buf);
  const m = typeof old === "string" && old.match(/^\/account\/avatar\/(\d{1,30}-\d{1,16}\.(jpg|png))$/);
  if (m && m[1].startsWith(uid + "-")) await env.ACCOUNTS.delete(`avatars/${m[1]}`).catch(() => {});
  return `/account/avatar/${name}`;
}

async function profileFrom(body, env, existing) {
  const uid = String(body.uid || "").replace(/\D/g, "");
  const handle = String(body.handle || "").replace(/^@+/, "").toLowerCase();
  if (!UID_RE.test(uid) || !HANDLE_RE.test(handle)) return null;
  const u = existing || { uid, created: new Date().toISOString(), tg: null, hideTg: false };
  u.handle = handle;
  const nick = clean(body.nick, 60);
  if (nick) u.nick = nick;
  u.avatar = await saveAvatar(env, uid, body.avatar, u.avatar);
  return u;
}

// ---- tg index: one Telegram ↔ one account ----------------------------------------------------------------------------
async function unlinkTg(env, u) {
  if (!u.tg) return;
  const idx = await readDoc(env, "tgindex");
  for (const [k, v] of Object.entries(idx)) if (v === u.uid) delete idx[k];
  await env.ACCOUNTS.put("tgindex", JSON.stringify(idx));
  u.tg = null;
}
async function uidByTg(env, { tg_id, tg_username }) {
  const idx = await readDoc(env, "tgindex");
  if (tg_id && /^\d{1,20}$/.test(String(tg_id))) { const v = idx[`id:${tg_id}`]; if (v) return v; }
  const name = String(tg_username || "").replace(/^@+/, "").toLowerCase();
  if (name && /^[a-z0-9_]{3,40}$/.test(name)) return idx[`u:${name}`] || null;
  return null;
}

// ---- catalog and reviews -------------------------------------------------------------------------------------------
const PRODUCTS_FILE = new URL("./products.json", import.meta.url);
async function products() {
  try { return JSON.parse(await fsp.readFile(PRODUCTS_FILE, "utf8")); } catch { return []; }
}
function summary(doc) {
  const dist = [0, 0, 0, 0, 0];
  let sum = 0, count = 0;
  for (const r of Object.values(doc)) { const s = Number(r.stars); if (s >= 1 && s <= 5) { dist[s - 1]++; sum += s; count++; } }
  return { avg: count ? Math.round((sum / count) * 10) / 10 : 0, count, dist };
}

async function reviewsList(env, pid) {
  const doc = await readDoc(env, `reviews/${pid}`);
  const docs = await badgeDocs(env);
  const items = [];
  for (const [uid, r] of Object.entries(doc)) {
    const u = await getUser(env, uid);
    if (!u) continue;
    items.push({ uid, stars: r.stars, text: r.text, at: r.at, edited: r.edited || null, user: publicUser(u, docs) });
  }
  items.sort((a, b) => String(b.edited || b.at).localeCompare(String(a.edited || a.at)));
  return { summary: summary(doc), items: items.slice(0, 300) };
}

// ---- sweep: expired login / link codes -----------------------------------------------------------------------------
export async function sweep(env) {
  const now = Date.now();
  for (const prefix of ["login/", "tglink/"]) {
    const ttl = prefix === "login/" ? LOGIN_TTL : TGLINK_TTL;
    const page = await env.ACCOUNTS.list({ prefix });
    for (const k of page.keys) {
      const rec = await env.ACCOUNTS.get(k.name, "json").catch(() => null);
      if (!rec || now - (rec.at || 0) > ttl) await env.ACCOUNTS.delete(k.name).catch(() => {});
    }
  }
}

// ---- router --------------------------------------------------------------------------------------------------------
export const isAccountsPath = (p) =>
  p === "/products.json" || p === "/tg.json" || p.startsWith("/account/") || p.startsWith("/reviews/") || /^\/u\/\d{1,30}\.json$/.test(p);

export async function handle(request, env, { local }) {
  const url = new URL(request.url);
  const p = url.pathname;
  const m = request.method;
  const body = async () => {
    if (m === "GET" || m === "HEAD") return {};
    const t = await request.text();
    if (t.length > 400 * 1024) throw Object.assign(new Error("too large"), { status: 413 });
    try { const j = JSON.parse(t || "{}"); return j && typeof j === "object" && !Array.isArray(j) ? j : {}; } catch { return {}; }
  };

  if (p === "/products.json" && m === "GET") {
    const list = await products();
    const out = [];
    for (const prod of list) out.push({ ...prod, rating: summary(await readDoc(env, `reviews/${prod.id}`)) });
    return json(out);
  }
  if (p === "/tg.json" && m === "GET") {
    const idx = await readDoc(env, "tgindex");
    const out = {};
    for (const [k, uid] of Object.entries(idx)) {
      if (!k.startsWith("id:")) continue;
      const u = await getUser(env, uid);
      if (u && u.tg && u.tg.username && !u.hideTg) out[uid] = u.tg.username;
    }
    return new Response(JSON.stringify(out), { headers: { ...JSON_HEADERS, "cache-control": "public, max-age=60" } });
  }
  const um = p.match(/^\/u\/(\d{1,30})\.json$/);
  if (um && m === "GET") {
    const u = await getUser(env, um[1]);
    return u ? json(publicUser(u, await badgeDocs(env))) : json({ error: "not_found" }, 404);
  }
  const av = p.match(/^\/account\/avatar\/(\d{1,30}-\d{1,16}\.(jpg|png))$/);
  if (av && m === "GET") {
    const buf = await env.ACCOUNTS.get(`avatars/${av[1]}`, "arrayBuffer");
    if (!buf) return new Response("not found", { status: 404 });
    return new Response(buf, { headers: { "content-type": av[2] === "jpg" ? "image/jpeg" : "image/png", "cache-control": "public, max-age=31536000, immutable" } });
  }

  // reviews
  const rv = p.match(/^\/reviews\/([a-z0-9-]{1,32})(\.json)?$/);
  if (rv) {
    const pid = rv[1];
    if (!(await products()).some((x) => x.id === pid)) return json({ error: "no_product" }, 404);
    if (m === "GET" && rv[2]) return json(await reviewsList(env, pid));
    if (rv[2]) return json({ error: "not_found" }, 404);
    const s = await session(request, env);
    if (!s) return json({ error: "login_required" }, 401);
    if (m === "POST") {
      const b = await body();
      const stars = Number(b.stars);
      if (!Number.isInteger(stars) || stars < 1 || stars > 5) return json({ error: "bad_stars" }, 400);
      const text = cleanText(b.text, REVIEW_MAX);
      return serialized(async () => {
        const doc = await readDoc(env, `reviews/${pid}`);
        const now = new Date().toISOString();
        const prev = doc[s.user.uid];
        doc[s.user.uid] = prev ? { ...prev, stars, text, edited: now } : { stars, text, at: now };
        await env.ACCOUNTS.put(`reviews/${pid}`, JSON.stringify(doc));
        return json({ ok: true, summary: summary(doc) });
      });
    }
    if (m === "DELETE") {
      const docs = await badgeDocs(env);
      const isOwner = String(docs.badges._owner || "") === s.user.uid;
      const target = url.searchParams.get("uid") || s.user.uid;
      if (target !== s.user.uid && !isOwner) return json({ error: "forbidden" }, 403);
      return serialized(async () => {
        const doc = await readDoc(env, `reviews/${pid}`);
        delete doc[target];
        await env.ACCOUNTS.put(`reviews/${pid}`, JSON.stringify(doc));
        return json({ ok: true, summary: summary(doc) });
      });
    }
    return json({ error: "method" }, 405);
  }

  if (!p.startsWith("/account/")) return json({ error: "not_found" }, 404);
  const sub = p.slice("/account/".length);

  // ---- login ----
  if (sub === "login/start" && m === "POST") {
    const b = await body();
    if (!/^[0-9a-f]{64}$/.test(String(b.h || ""))) return json({ error: "bad_request" }, 400);
    const c = code();
    await env.ACCOUNTS.put(`login/${c}`, JSON.stringify({ h: b.h, at: Date.now() }));
    return json({ code: c, expires: LOGIN_TTL / 1000 });
  }
  if (sub === "login/confirm" && m === "POST") {
    const b = await body();
    const c = String(b.code || "");
    if (!CODE_RE.test(c)) return json({ error: "bad_code" }, 400);
    return serialized(async () => {
      const rec = await env.ACCOUNTS.get(`login/${c}`, "json");
      if (!rec || Date.now() - rec.at > LOGIN_TTL) return json({ error: "expired" }, 410);
      if (rec.uid) return json({ error: "used" }, 409);
      const uid = String(b.uid || "").replace(/\D/g, "");
      const u = await profileFrom(b, env, await getUser(env, uid));
      if (!u) return json({ error: "bad_profile" }, 400);
      await putUser(env, u);
      rec.uid = u.uid;
      // 2.1.43 (owner 27.11: «не дай возможность подделать саппорта»): the uid alone proves nothing, so the session gets
      // the beta only when the mod also shows the account's verification token (badge server, verify.js: a code left
      // as a comment by the account itself). Its hash rides with the session and is checked on every beta request.
      const vh = await verifyHash(env, u.uid, b.verify);
      if (vh) rec.vh = vh;
      await env.ACCOUNTS.put(`login/${c}`, JSON.stringify(rec));
      return json({ ok: true });
    });
  }
  if (sub === "login/claim" && m === "POST") {
    const b = await body();
    const c = String(b.code || "");
    if (!CODE_RE.test(c) || typeof b.secret !== "string" || b.secret.length < 32 || b.secret.length > 200) return json({ error: "bad_request" }, 400);
    return serialized(async () => {
      const rec = await env.ACCOUNTS.get(`login/${c}`, "json");
      if (!rec || Date.now() - rec.at > LOGIN_TTL) return json({ error: "expired" }, 410);
      if (rec.h !== await sha256(b.secret)) return json({ error: "forbidden" }, 403);
      if (rec.cancel) { await env.ACCOUNTS.delete(`login/${c}`); return json({ error: "cancelled" }, 410); }
      if (!rec.uid) return json({ pending: true }, 202);
      await env.ACCOUNTS.delete(`login/${c}`);
      const u = await getUser(env, rec.uid);
      if (!u) return json({ error: "expired" }, 410);
      const t = code(40).replace(/[^a-z0-9]/g, "");
      await env.ACCOUNTS.put(`sessions/${await sha256(t)}`, JSON.stringify({ uid: u.uid, at: new Date().toISOString(), vh: rec.vh || null }));
      const docs = await badgeDocs(env);
      return json({ session: t, user: privateUser(u, docs), owner: String(docs.badges._owner || "") === u.uid,
                    beta: rec.vh ? roleFor(u.uid, docs) : null, verified: !!rec.vh });
    });
  }
  if (sub === "login/cancel" && m === "POST") {
    const b = await body();
    const c = String(b.code || "");
    if (!CODE_RE.test(c)) return json({ error: "bad_code" }, 400);
    return serialized(async () => {
      const rec = await env.ACCOUNTS.get(`login/${c}`, "json");
      if (rec && !rec.uid) { rec.cancel = true; await env.ACCOUNTS.put(`login/${c}`, JSON.stringify(rec)); }
      return json({ ok: true });
    });
  }

  // ---- the mod's check in a beta build (2.1.43, owner: «если просто ипа кинут тому, у кого нету саппорта, ничего не
  // заработает»): the account logged in on that phone, proved by its verification token, must have the beta now.
  if (sub === "beta-check" && m === "POST") {
    const b = await body();
    const uid = String(b.uid || "").replace(/\D/g, "");
    const h = await verifyHash(env, uid, request.headers.get("x-skytok-verify"));
    if (!h) return json({ error: "verify_required", reason: "verify_required" }, 401);
    badgeCache.at = 0;
    const role = roleFor(uid, await badgeDocs(env));
    return role ? json({ ok: true, role }) : json({ error: "no_support", reason: "no_support" }, 403);
  }

  // ---- from the mod, no session ----
  if (sub === "refresh" && m === "POST") {
    const b = await body();
    const uid = String(b.uid || "").replace(/\D/g, "");
    return serialized(async () => {
      const existing = await getUser(env, uid);
      if (!existing) return json({ error: "no_account" }, 404);
      const u = await profileFrom(b, env, existing);
      if (!u) return json({ error: "bad_profile" }, 400);
      await putUser(env, u);
      return json({ ok: true });
    });
  }
  if (sub === "tg/visibility" && m === "POST") {
    const b = await body();
    const uid = String(b.uid || "").replace(/\D/g, "");
    return serialized(async () => {
      const u = await getUser(env, uid);
      if (!u) return json({ error: "no_account" }, 404);
      u.hideTg = !!b.hidden;
      await putUser(env, u);
      return json({ ok: true, hidden: u.hideTg });
    });
  }

  // ---- the Telegram bot ----
  if (sub.startsWith("bot/")) {
    if (!local || !tokenOK(request, env)) return json({ error: "forbidden" }, 403);
    const lk = sub.match(/^bot\/tglink\/([a-z0-9]{16})$/);
    if (lk) {
      const rec = await env.ACCOUNTS.get(`tglink/${lk[1]}`, "json");
      if (!rec || Date.now() - rec.at > TGLINK_TTL) return json({ error: "expired" }, 410);
      const u = await getUser(env, rec.uid);
      if (!u) return json({ error: "expired" }, 410);
      if (m === "GET") return json({ uid: u.uid, handle: u.handle, nick: u.nick || u.handle });
      if (m !== "POST") return json({ error: "method" }, 405);
      const b = await body();
      const id = String(b.tg_id || "");
      if (!/^\d{1,20}$/.test(id)) return json({ error: "bad_tg" }, 400);
      const uname = String(b.tg_username || "").replace(/^@+/, "").toLowerCase();
      return serialized(async () => {
        const idx = await readDoc(env, "tgindex");
        // The Telegram was linked to another account: it moves here.
        const was = idx[`id:${id}`];
        if (was && was !== u.uid) { const o = await getUser(env, was); if (o) { o.tg = null; await putUser(env, o); } }
        for (const [k, v] of Object.entries(idx)) if (v === u.uid || (was && v === was)) delete idx[k];
        idx[`id:${id}`] = u.uid;
        if (/^[a-z0-9_]{3,40}$/.test(uname)) idx[`u:${uname}`] = u.uid;
        await env.ACCOUNTS.put("tgindex", JSON.stringify(idx));
        u.tg = { id, username: /^[a-z0-9_]{3,40}$/.test(uname) ? String(b.tg_username).replace(/^@+/, "") : null,
                 name: clean(b.tg_name, 64) || null, at: new Date().toISOString() };
        await putUser(env, u);
        await env.ACCOUNTS.delete(`tglink/${lk[1]}`);
        return json({ ok: true, uid: u.uid, handle: u.handle });
      });
    }
    if (sub === "bot/unlink" && m === "POST") {
      const b = await body();
      return serialized(async () => {
        const uid = await uidByTg(env, b);
        const u = uid ? await getUser(env, uid) : null;
        if (!u) return json({ error: "not_linked" }, 404);
        await unlinkTg(env, u);
        await putUser(env, u);
        return json({ ok: true, uid: u.uid, handle: u.handle });
      });
    }
    return json({ error: "not_found" }, 404);
  }

  // ---- with a session ----
  const s = await session(request, env);
  if (!s) return json({ error: "login_required" }, 401);
  const u = s.user;
  if (sub === "me" && m === "GET") {
    const docs = await badgeDocs(env);
    const verified = await verifyKnown(env, u.uid, s.rec.vh);
    return json({ user: privateUser(u, docs), owner: String(docs.badges._owner || "") === u.uid,
                  beta: verified ? roleFor(u.uid, docs) : null, verified });
  }
  if (sub === "logout" && m === "POST") { await env.ACCOUNTS.delete(s.key); return json({ ok: true }); }
  if (sub === "settings" && m === "POST") {
    const b = await body();
    return serialized(async () => {
      const cur = await getUser(env, u.uid);
      if ("hideTg" in b) cur.hideTg = !!b.hideTg;
      await putUser(env, cur);
      return json({ ok: true, user: privateUser(cur, await badgeDocs(env)) });
    });
  }
  if (sub === "tg/start" && m === "POST") {
    const c = code();
    await env.ACCOUNTS.put(`tglink/${c}`, JSON.stringify({ uid: u.uid, at: Date.now() }));
    return json({ url: `https://t.me/${BOT_USERNAME}?start=link_${c}`, expires: TGLINK_TTL / 1000 });
  }
  if (sub === "tg" && m === "DELETE") {
    return serialized(async () => {
      const cur = await getUser(env, u.uid);
      await unlinkTg(env, cur);
      await putUser(env, cur);
      return json({ ok: true });
    });
  }
  return json({ error: "not_found" }, 404);
}
