// MeowTok — © 2025-2026 @m3owmeres («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @m3owmeres if you reuse this code.
// meowtok badges backend: JSON documents in Workers KV.
//   GET  /badges.json   public, the list every meowtok install downloads at launch
//   PUT  /badges.json   replaces it; needs "Authorization: Bearer <token>", token ∈ secret WRITE_TOKENS
//   GET  /me.json       public: what each user set for themselves (0.45, owner's list 0.42)
//                       {uid: {color:"#RRGGBB"|null, grad:bool, order:[bid…], custom:{cid:{title,desc,img}}}}
//   PUT  /me/<uid>      the user's own entry. 2.1.8 bound it to the first device's secret; 2.1.19 (owner) takes it
//                       from any device again, with the write limits of the VPS front and a short history per entry
//                       (mehist:<uid>, the last 5 versions) for an admin to undo vandalism. Plain colours for everyone;
//                       gradients stay with badges. A custom badge can be edited only by its holder and never named
//                       like a catalog badge (also not with look-alike letters or invisible characters).
//   DELETE /sec/<uid>   admins only: drops the uid's device binding (the next write binds again)
//   /rebind/…           2.1.9: a new device asks for the binding, an admin moves it (see rebind())
//   me.json also carries "frame" (the avatar frame a user wears for everyone) and "name" (handle), (2.1.29)
//   "ownerGrad": the creator badge's own two colours, set only by its holder, and (2.1.42) "gp": the badge whose gradient
//   the nick shows.
//   GET  /rec.json      public: recommended accounts {uid: {by, byName, reason, at}}
//   PUT  /rec/<uid>     admins only (WRITE_TOKENS): {byName, reason}; DELETE removes it
//   /verify…            2.1.40: account verification by a comment (verify.js); with it turned on, PUT /me needs its token
// The mod validates privileged grants itself (only `_owner` may grant owner/developer/custom), so this
// server only decides who may write at all. Give a token to the owner and to each developer.
import { handleVerify, enforced, verifiedRequest } from "./verify.js";
const KEY = "badges";
const MAX_BYTES = 512 * 1024;
const ME_BODY_MAX = 400 * 1024;        // one PUT /me (a base64 PNG of ≤128 KB fits)
const ME_DOC_MAX = 8 * 1024 * 1024;    // me.json as a whole: past this, new entries are refused (the disk stays safe)
const BACKUPS = 20;                    // previous badges.json versions kept (bak:<n>)

// 2.1.8: every write goes through one queue, so two writers never read the same document and lose each other's change.
let writeChain = Promise.resolve();
function serialized(fn) {
  const run = writeChain.then(fn, fn);
  writeChain = run.catch(() => {});
  return run;
}
const JSON_HEADERS = {
  "content-type": "application/json; charset=utf-8",
  "cache-control": "no-store",
  "access-control-allow-origin": "*",
};
const RESERVED = ["owner", "developer", "создатель", "разработчик", "supporter", "old", "олд", "bughunter", "meowtok", "admin", "админ", "verified", "рекомендуемый", "manager", "менеджер", "фишка-дел", "помощь в разработке", "helper", "тестер", "tester", "друг", "friend", "сладость", "sweet"];

// 2.1.8: names compared by their «skeleton»: compatibility form, no invisible / formatting characters, lower case,
// Cyrillic and Greek look-alikes as their Latin twins, only letters and digits.
const HOMO = { "а": "a", "в": "b", "е": "e", "ё": "e", "к": "k", "м": "m", "н": "h", "о": "o", "р": "p", "с": "c", "т": "t", "у": "y", "х": "x",
  "і": "i", "ї": "i", "ј": "j", "ѕ": "s", "ԁ": "d", "ɡ": "g", "ɩ": "i", "α": "a", "ο": "o", "ρ": "p", "ε": "e", "κ": "k", "ν": "v", "τ": "t", "υ": "u", "χ": "x",
  "0": "o", "1": "l", "3": "e", "4": "a", "5": "s", "@": "a", "$": "s" };
const INVISIBLE = /[\p{Cf}\p{Cc}\p{Co}\p{Cn}\u115F\u1160\u3164\uFFA0\u2800]/u;
function skeleton(text) {
  const t = String(text).normalize("NFKC").toLowerCase().replace(/[\p{Cf}\p{Mn}\p{Me}]/gu, "");
  return [...t].map((ch) => HOMO[ch] || ch).join("").replace(/[^\p{L}\p{N}]/gu, "");
}
const RESERVED_SK = RESERVED.map(skeleton);
function reservedName(title) {
  const sk = skeleton(title);
  if (!sk) return true;
  return RESERVED_SK.some((r) => sk === r || (r.length >= 5 && sk.includes(r)));
}

function tokenInList(given, csv) {
  if (!given) return false;
  return String(csv || "")
    .split(",").map((t) => t.trim()).filter(Boolean)
    .some((t) => t.length === given.length && [...t].reduce((a, c, i) => a | (c.charCodeAt(0) ^ given.charCodeAt(i)), 0) === 0);
}

function tokenOK(request, env) {
  const given = (request.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  return tokenInList(given, env.WRITE_TOKENS) || tokenInList(given, env.OWNER_TOKENS);
}

function ownerTokenOK(request, env) {
  const given = (request.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  if (String(env.OWNER_TOKENS || "").trim()) return tokenInList(given, env.OWNER_TOKENS);
  return tokenInList(given, env.WRITE_TOKENS);
}

const OWNER_ONLY_BADGES = new Set(["owner", "developer", "friend", "sweet", "zhyrny"]);
function mutatesOwnerOnlyFields(prevDoc, nextDoc) {
  if (JSON.stringify(prevDoc._owner || null) !== JSON.stringify(nextDoc._owner || null)) return true;
  if (JSON.stringify(prevDoc._frames || {}) !== JSON.stringify(nextDoc._frames || {})) return true;
  const uids = new Set([...Object.keys(prevDoc), ...Object.keys(nextDoc)]);
  for (const uid of uids) {
    if (uid.startsWith("_")) continue;
    const a = (prevDoc[uid] && typeof prevDoc[uid] === "object") ? prevDoc[uid] : {};
    const b = (nextDoc[uid] && typeof nextDoc[uid] === "object") ? nextDoc[uid] : {};
    if (Boolean(a.canCustomFrame) !== Boolean(b.canCustomFrame)) return true;
    const ba = Array.isArray(a.badges) ? a.badges : [];
    const bb = Array.isArray(b.badges) ? b.badges : [];
    for (const id of new Set([...ba, ...bb])) {
      if (OWNER_ONLY_BADGES.has(id) || String(id).startsWith("c")) {
        if (ba.includes(id) !== bb.includes(id)) return true;
      }
    }
    if (JSON.stringify(a.custom || {}) !== JSON.stringify(b.custom || {})) return true;
  }
  return false;
}

const json = (obj, status = 200) => new Response(JSON.stringify(obj), { status, headers: JSON_HEADERS });

// Custom badge pictures: /img/<cid>-<version>.png, PNG only, ≤ 128 KB. Names are versioned
// by the mod, so a stored picture never changes and can be cached for good.
const IMG_RE = /^\/img\/([A-Za-z0-9_-]{1,64}\.png)$/;
const IMG_MAX = 128 * 1024;
const PNG_SIG = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
const isPNG = (buf) => { const h = new Uint8Array(buf.slice(0, 8)); return h.length === 8 && PNG_SIG.every((b, i) => h[i] === b); };

async function image(request, env, name) {
  if (request.method === "GET") {
    const buf = await env.BADGES.get("img:" + name, "arrayBuffer");
    if (!buf) return new Response("not found", { status: 404 });
    return new Response(buf, { headers: { "content-type": "image/png", "cache-control": "public, max-age=31536000, immutable", "access-control-allow-origin": "*" } });
  }
  if (request.method === "PUT") {
    if (!tokenOK(request, env)) return json({ error: "bad token" }, 401);
    const buf = await request.arrayBuffer();
    if (buf.byteLength > IMG_MAX) return json({ error: "too large" }, 413);
    if (!isPNG(buf)) return json({ error: "not a png" }, 400);
    await env.BADGES.put("img:" + name, buf);
    return json({ ok: true });
  }
  return new Response("method not allowed", { status: 405 });
}

async function sha256(text) {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function readDoc(env, key) {
  try { return JSON.parse((await env.BADGES.get(key)) || "{}"); } catch { return {}; }
}

function b64ToBuf(s) {
  const bin = atob(s);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out.buffer;
}

const REBIND_MAX = 300;   // pending requests kept; the oldest go first
async function rebind(request, env, uid, approve) {
  const all = await readDoc(env, "rebind");
  if (request.method === "POST" && !approve) {
    const text = await request.text();
    if (text.length > 2000) return json({ error: "too large" }, 413);
    let body;
    try { body = JSON.parse(text); } catch { return json({ error: "bad json" }, 400); }
    const secret = typeof body?.secret === "string" ? body.secret : "";
    if (secret.length < 16 || secret.length > 200) return json({ error: "no secret" }, 401);
    const h = await sha256(secret);
    const bound = ((await env.BADGES.get("sec:" + uid)) || "").trim();
    if (!bound || bound === h) return json({ ok: true, bound: true });   // nothing to move
    const name = String(body.name || "").replace(/[^\p{L}\p{N}._ -]/gu, "").slice(0, 40);
    all[uid] = { h, name, at: Math.floor(Date.now() / 1000) };
    const keys = Object.keys(all).sort((a, b) => all[a].at - all[b].at);
    while (keys.length > REBIND_MAX) delete all[keys.shift()];
    await env.BADGES.put("rebind", JSON.stringify(all));
    return json({ ok: true, pending: true });
  }
  if (!tokenOK(request, env)) return json({ error: "bad token" }, 401);
  const req = all[uid];
  if (!req) return json({ error: "no request" }, 404);
  if (approve && request.method === "POST") await env.BADGES.put("sec:" + uid, req.h);
  else if (request.method !== "DELETE") return new Response("method not allowed", { status: 405 });
  delete all[uid];
  await env.BADGES.put("rebind", JSON.stringify(all));
  return json({ ok: true });
}

async function putMe(request, env, uid) {
  // 2.1.40: once the owner turns verification on (PUT /verify.json), only a phone that proved the account (verify.js)
  // or an admin writes its entry. 428, not 403: the front counts 401/403 as a failed sign-in.
  if (!tokenOK(request, env) && await enforced(env) && !(await verifiedRequest(request, env, uid)))
    return json({ error: "verify" }, 428);
  const text = await request.text();
  if (text.length > ME_BODY_MAX) return json({ error: "too large" }, 413);
  let body;
  try { body = JSON.parse(text); } catch { return json({ error: "bad json" }, 400); }
  if (!body || typeof body !== "object" || Array.isArray(body)) return json({ error: "bad json" }, 400);
  // 2.1.19 (owner: «убери задумку, что на каждом устройстве свой код для значков и т. д., сделай просто: если ты на
  // аккаунте в TikTok, ты с ним что угодно делать можешь»): no device binding any more, the account's entry is taken from
  // any device (the mod writes only the uid it is logged in with). What is left against vandalism: the VPS front limits
  // writes per address and logs each one (server/vps/server.mjs), and the last versions of every entry are kept
  // (mehist:<uid>), so an admin can put a spoiled one back. Granting badges stays with the admin tokens only.
  const me = await readDoc(env, "me");
  if (!me[uid] && text.length + JSON.stringify(me).length > ME_DOC_MAX) return json({ error: "storage full" }, 507);
  const entry = { ...(me[uid] || {}) };
  if ("color" in body) {
    if (body.color === null || body.color === "") delete entry.color;
    else if (/^#[0-9A-Fa-f]{6}$/.test(String(body.color))) entry.color = String(body.color).toUpperCase();
    else return json({ error: "bad color" }, 400);
  }
  if ("grad" in body) entry.grad = !!body.grad;
  // 2.1.4: the joke «country» the user posts from (a fixed set of keys), null = none.
  if ("jc" in body) {
    const JC = ["antarctica", "atlantis", "moon", "mars", "eldorado", "shambhala", "cloudland"];
    if (body.jc === null || body.jc === "") delete entry.jc;
    else if (JC.includes(String(body.jc))) entry.jc = String(body.jc);
    else return json({ error: "bad jc" }, 400);
  }
  // 0.84: the avatar frame this user wears for everyone (0 = none), and their current @handle.
  if ("frame" in body) {
    const f = Number(body.frame);
    if (!Number.isInteger(f) || f < 0 || f > 999) return json({ error: "bad frame" }, 400);
    if (f === 0) delete entry.frame; else entry.frame = f;
  }
  if ("name" in body) {
    const n = String(body.name || "").toLowerCase();
    if (!/^[a-z0-9._]{1,40}$/.test(n)) return json({ error: "bad name" }, 400);
    entry.name = n;
  }
  // 1.3.46: user's chosen active frame ("_none", "_own", or a granted frame ID) + personal custom frame (when canCustomFrame is granted).
  if ("framePick" in body) {
    if (body.framePick === null || body.framePick === "") delete entry.framePick;
    else if (typeof body.framePick === "string" && body.framePick.length <= 40 && !INVISIBLE.test(body.framePick)) entry.framePick = body.framePick.trim();
    else return json({ error: "bad framePick" }, 400);
  }
  if ("ownFrame" in body) {
    if (body.ownFrame === null) delete entry.ownFrame;
    else if (body.ownFrame && typeof body.ownFrame === "object") {
      const held = await readDoc(env, KEY);
      const u = held[uid] || {};
      const allowed = Boolean(u.canCustomFrame) || (Array.isArray(u.badges) && u.badges.includes("owner"));
      if (!allowed) return json({ error: "no frame access" }, 403);
      const f = body.ownFrame;
      const title = String(f.title || "").trim().slice(0, 32) || "Своя рамка";
      const style = String(f.style || "rays").trim().slice(0, 24);
      const c1 = String(f.c1 || "#7DD3FC").toUpperCase();
      const c2 = String(f.c2 || "#A78BFA").toUpperCase();
      if (!/^#[0-9A-F]{6}$/.test(c1) || !/^#[0-9A-F]{6}$/.test(c2) || INVISIBLE.test(title)) return json({ error: "bad ownFrame" }, 400);
      entry.ownFrame = { title, style, c1, c2, spin: Boolean(f.spin) };
    } else return json({ error: "bad ownFrame" }, 400);
  }
  // 2.1.42 (owner 27.11, through the patcher): which of the user's badges colours the nick (the mod's «badges.gradPick»), so
  // the patcher shows the gradient picked in the mod; null / "" clears it. Which badges a user holds is the mod's and the
  // patcher's business (the creator's own badge is not listed per uid), so it is taken as it comes.
  if ("gp" in body) {
    if (body.gp === null || body.gp === "") delete entry.gp;
    else if (typeof body.gp === "string" && body.gp.length <= 40 && !INVISIBLE.test(body.gp) && body.gp.trim() === body.gp) entry.gp = body.gp;
    else return json({ error: "bad gp" }, 400);
  }
  if ("order" in body) {
    if (!Array.isArray(body.order) || body.order.length > 30 || body.order.some((b) => typeof b !== "string" || b.length > 40))
      return json({ error: "bad order" }, 400);
    entry.order = body.order;
  }
  // 2.1.29 (owner: «свой выбираемый градиент для бейджа создателя»): the holder of the creator badge picks its two colours
  // (["#RRGGBB", "#RRGGBB"]; null puts the catalog's back). Nobody else can colour it.
  if ("ownerGrad" in body) {
    if (body.ownerGrad === null) delete entry.ownerGrad;
    else {
      const held = await readDoc(env, KEY);
      const has = held[uid] && Array.isArray(held[uid].badges) && held[uid].badges.includes("owner");
      if (!has) return json({ error: "not your badge" }, 403);
      const g = body.ownerGrad;
      if (!Array.isArray(g) || g.length !== 2 || !g.every((x) => /^#[0-9A-Fa-f]{6}$/.test(String(x)))) return json({ error: "bad gradient" }, 400);
      entry.ownerGrad = g.map((x) => String(x).toUpperCase());
    }
  }
  if (body.custom && typeof body.custom === "object") {
    const badges = await readDoc(env, KEY);
    const held = (badges[uid] && badges[uid].custom) || {};
    const custom = { ...(entry.custom || {}) };
    for (const [cid, c] of Object.entries(body.custom)) {
      if (!held[cid]) return json({ error: "not your custom badge" }, 403);
      const title = String((c && c.title) || "").trim().slice(0, 32);
      const desc = String((c && c.desc) || "").trim().slice(0, 120);
      if (!title || INVISIBLE.test(title) || reservedName(title)) return json({ error: "reserved name" }, 400);
      if (INVISIBLE.test(desc)) return json({ error: "bad description" }, 400);
      const out = { title, desc };
      // 2.1.4 (owner: «кастом бейджу можно сделать кастом градиент из двух цветов»): grad = ["#RRGGBB", "#RRGGBB"].
      if (Array.isArray(c.grad)) {
        if (c.grad.length !== 2 || !c.grad.every((x) => /^#[0-9A-Fa-f]{6}$/.test(String(x)))) return json({ error: "bad gradient" }, 400);
        out.grad = c.grad.map((x) => String(x).toUpperCase());
      } else if (c.grad === undefined && custom[cid] && custom[cid].grad) out.grad = custom[cid].grad;
      if (c.png) {
        const buf = b64ToBuf(String(c.png));
        if (buf.byteLength > IMG_MAX || !isPNG(buf)) return json({ error: "bad picture" }, 400);
        const name = `me-${uid}-${Date.now()}.png`;
        await env.BADGES.put("img:" + name, buf);
        out.img = "/img/" + name;
        // The picture it replaces is gone with it (each write used to leave its old file on the disk).
        const old = custom[cid] && custom[cid].img;
        const oldName = typeof old === "string" && old.startsWith(`/img/me-${uid}-`) ? old.slice(5) : null;
        if (oldName && /^[A-Za-z0-9_-]{1,64}\.png$/.test(oldName)) await env.BADGES.delete("img:" + oldName).catch(() => {});
      } else if (custom[cid] && custom[cid].img) out.img = custom[cid].img;
      custom[cid] = out;
    }
    entry.custom = custom;
  }
  if (me[uid] && JSON.stringify(me[uid]) !== JSON.stringify(entry)) {
    let hist = [];
    try { hist = JSON.parse((await env.BADGES.get("mehist:" + uid)) || "[]"); } catch { hist = []; }
    if (!Array.isArray(hist)) hist = [];
    hist.unshift({ at: Date.now(), entry: me[uid] });
    await env.BADGES.put("mehist:" + uid, JSON.stringify(hist.slice(0, 5)));
  }
  me[uid] = entry;
  await env.BADGES.put("me", JSON.stringify(me));
  return json({ ok: true, entry });
}

async function rec(request, env, uid) {
  if (!tokenOK(request, env)) return json({ error: "bad token" }, 401);
  const doc = await readDoc(env, "rec");
  if (request.method === "DELETE") {
    delete doc[uid];
  } else {
    let body;
    try { body = await request.json(); } catch { return json({ error: "bad json" }, 400); }
    doc[uid] = {
      byName: String(body.byName || "").slice(0, 40),
      by: String(body.by || "").replace(/\D/g, "").slice(0, 30),
      reason: String(body.reason || "").slice(0, 140),
      // 2.1.17 (owner: «помимо «рекомендовано» добавь «не рекомендовано», противоположность»): the record's kind
      kind: body.kind === "bad" ? "bad" : "good",
      at: Math.floor(Date.now() / 1000),
    };
  }
  await env.BADGES.put("rec", JSON.stringify(doc));
  return json({ ok: true });
}

export default {
  async fetch(request, env) {
    const { pathname } = new URL(request.url);
    if (request.method === "OPTIONS") {
      return new Response(null, { headers: { ...JSON_HEADERS, "access-control-allow-methods": "GET, PUT, POST, DELETE", "access-control-allow-headers": "authorization, content-type, x-meowtok-verify" } });
    }
    const img = pathname.match(IMG_RE);
    if (img) return request.method === "GET" ? image(request, env, img[1]) : serialized(() => image(request, env, img[1]));

    if (pathname === "/verify.json" || pathname.startsWith("/verify/")) {
      const r = await handleVerify(request, env, pathname, (req) => tokenOK(req, env));
      if (r) return r;
    }
    if (pathname === "/me.json" && request.method === "GET")
      return new Response((await env.BADGES.get("me")) || "{}", { headers: JSON_HEADERS });
    if (pathname === "/rec.json" && request.method === "GET")
      return new Response((await env.BADGES.get("rec")) || "{}", { headers: JSON_HEADERS });
    const meM = pathname.match(/^\/me\/(\d{1,30})$/);
    if (meM) {
      if (request.method === "PUT") return serialized(() => putMe(request, env, meM[1]));
      if (request.method === "DELETE") {
        if (!tokenOK(request, env)) return json({ error: "bad token" }, 401);
        return serialized(async () => {
          const me = await readDoc(env, "me");
          delete me[meM[1]];
          await env.BADGES.put("me", JSON.stringify(me));
          await env.BADGES.delete("sec:" + meM[1]);
          return json({ ok: true });
        });
      }
      return new Response("method not allowed", { status: 405 });
    }
    // 2.1.9 (owner: «цвета ников не дает менять: other device»): a device that is not the bound one asks for the
    // binding; the Telegram bot shows the request to the owner and the admins, one of them moves it (or refuses).
    //   POST   /rebind/<uid>      {secret, name}  anyone (rate-limited by the server); one pending request per uid
    //   GET    /rebind.json                       admins: the pending requests {uid: {h, name, at}}
    //   POST   /rebind/<uid>/ok                   admins: the uid is bound to the requesting device
    //   DELETE /rebind/<uid>                      admins: the request is dropped
    if (pathname === "/rebind.json" && request.method === "GET") {
      if (!tokenOK(request, env)) return json({ error: "bad token" }, 401);
      return new Response((await env.BADGES.get("rebind")) || "{}", { headers: JSON_HEADERS });
    }
    const rbM = pathname.match(/^\/rebind\/(\d{1,30})(\/ok)?$/);
    if (rbM) return serialized(() => rebind(request, env, rbM[1], !!rbM[2]));
    // 0.84: an admin forgets which device owns a uid (the next write binds the device it comes from).
    const secM = pathname.match(/^\/sec\/(\d{1,30})$/);
    if (secM && request.method === "DELETE") {
      if (!tokenOK(request, env)) return json({ error: "bad token" }, 401);
      await env.BADGES.delete("sec:" + secM[1]);
      return json({ ok: true });
    }
    const recM = pathname.match(/^\/rec\/(\d{1,30})$/);
    if (recM && (request.method === "PUT" || request.method === "DELETE")) return serialized(() => rec(request, env, recM[1]));

    if (pathname !== "/badges.json") return new Response("not found", { status: 404 });

    if (request.method === "GET") {
      const cur = (await env.BADGES.get(KEY)) || "{}";
      return new Response(cur, { headers: { ...JSON_HEADERS, etag: `"${await sha256(cur)}"` } });
    }
    if (request.method === "PUT") {
      if (!tokenOK(request, env)) return json({ error: "bad token" }, 401);
      const text = await request.text();
      if (text.length > MAX_BYTES) return json({ error: "too large" }, 413);
      let doc;
      try { doc = JSON.parse(text); } catch { doc = null; }
      if (!doc || typeof doc !== "object" || Array.isArray(doc)) return json({ error: "not an object" }, 400);
      // 2.1.8: a writer that read the document first sends its hash (If-Match); if someone wrote in between, it gets
      // 412 and reads again instead of overwriting that change. The previous version is kept as a backup.
      return serialized(async () => {
        const cur = (await env.BADGES.get(KEY)) || "{}";
        const want = (request.headers.get("if-match") || "").replace(/"/g, "").trim();
        if (want && want !== await sha256(cur)) return json({ error: "changed", etag: await sha256(cur) }, 412);
        let prevDoc = {};
        try { prevDoc = JSON.parse(cur); } catch {}
        if (!ownerTokenOK(request, env) && mutatesOwnerOnlyFields(prevDoc, doc)) {
          return json({ error: "owner token required" }, 403);
        }
        const n = (Number(await env.BADGES.get("bak:next")) || 0) % BACKUPS;
        await env.BADGES.put("bak:" + n, cur);
        await env.BADGES.put("bak:next", String(n + 1));
        const next = JSON.stringify(doc);
        await env.BADGES.put(KEY, next);
        return json({ ok: true, etag: await sha256(next) });
      });
    }
    return new Response("method not allowed", { status: 405 });
  },
};
