// MeowTok — © 2025-2026 @m3owmeres («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @m3owmeres if you reuse this code.
// Account verification by a comment (2.1.40, owner: «верификация аккаунта: сервер генерирует случайный код, ты вставляешь
// его в публичное место, где сервер может его прочитать; сделай, что код приходит комментарием под видео автора; после
// успешной верификации комментарий сам удаляется»).
//
// Why: an account id is public (every profile a phone loads carries it), so «I am <id>, let me change its badges» proves
// nothing. The server hands out a code nobody else has; the account writes it in a comment under one of the author's
// videos; the server reads that video's public comments and sees the code there, written by that very account. Only the
// account itself can comment as itself, so whoever got the code for it owns it.
//
// A code alone sits where anybody can read it, so it comes with a secret («holder») that never goes in a comment: only
// the phone that asked for the code can spend it. The server answers a spent code with a token (kept on the phone, sent
// with every change as x-meowtok-verify); the comment can then go (the mod deletes it, the server returns its id).
//
//   GET    /verify.json                 public: {enforce, aweme, link, author} — the video to comment under
//   PUT    /verify.json                 admins: {enforce: bool} — whether changes need a token at all (off: anything goes,
//                                       as before 2.1.40, so the mods that cannot verify yet keep working until the owner
//                                       turns it on)
//   POST   /verify/<uid>                {holder?, fresh?} → {code, holder, until, aweme, link, author}
//   POST   /verify/<uid>/check          {holder, aweme?} → {token, cid, aweme} once the comment is there
//   GET    /verify/<uid>                x-meowtok-verify: token → {verified}
//   DELETE /verify/<uid>                admins: the account's tokens and codes go
//
// TikTok is read the way any visitor reads it (its public comment list and video page), from this server, at most
// READS_PER_MIN times a minute for everyone together.

const AWEME = "7712247526111317270";            // the author's video the code goes under (the owner's link)
// 2.1.45 (owner 27.11): the code may go under any of these videos of his (the mod posts it under one of them at random);
// any other video of his is still taken, after a look at its page
const VIDEOS = ["7712247526111317270", "7711112281345543446", "7710678832746974486", "7709641738192751894",
  "7708852990991453462", "7708323326476782870", "7707294608442526998", "7706118036377341206",
  "7704749705783168278", "7704718717166325014", "7704361408892472598", "7703566683591462166"];
const LINK = "https://vm.tiktok.com/ZN8HeL5M2/";
const AUTHOR_ID = "7555802330240336918";        // @m3owmeres: any of this account's videos will do
const AUTHOR_NAME = "m3owmeres";
const UA = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1";

const CODE_LIVES = 30 * 60;        // s: a code is good this long (the one before it as long again after a fresh one)
const ASKERS = 5;                  // codes out per account at once, one per asking phone
const TOKENS = 5;                  // phones (or reinstalls) verified per account at once
const TRIES = 40;                  // checks per code
const SPACING = 3;                 // s between two checks of one code
const READS_PER_MIN = 30;          // TikTok pages read per minute, all accounts together
const PAGES = 8;                   // comment pages (50 each) read per check

const JSONH = { "content-type": "application/json; charset=utf-8", "cache-control": "no-store", "access-control-allow-origin": "*" };
const json = (obj, status = 200) => new Response(JSON.stringify(obj), { status, headers: JSONH });
const now = () => Math.floor(Date.now() / 1000);
const isHolder = (h) => typeof h === "string" && /^[0-9a-f]{32}$/.test(h);
const isAweme = (a) => typeof a === "string" && /^\d{8,25}$/.test(a);

function hex(bytes) { return [...bytes].map((b) => b.toString(16).padStart(2, "0")).join(""); }
function random(n) { const b = new Uint8Array(n); crypto.getRandomValues(b); return b; }
async function sha256(text) {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return hex(new Uint8Array(d));
}
// short, easy to read and to type: no 0/o, 1/l/i
const ALPHA = "abcdefghjkmnpqrstuvwxyz23456789";
function newCode() {
  const b = random(7);
  return "meowtok-" + [...b].map((x) => ALPHA[x % ALPHA.length]).join("");
}

async function readJSON(env, key, fallback) {
  try { const t = await env.BADGES.get(key); return t ? JSON.parse(t) : fallback; } catch { return fallback; }
}

// ---- reading TikTok ------------------------------------------------------------------------------------------------
const reads = [];
function aReadToSpare() {
  const t = Date.now();
  while (reads.length && t - reads[0] > 60000) reads.shift();
  if (reads.length >= READS_PER_MIN) return false;
  reads.push(t);
  return true;
}
async function tiktok(url, kind) {
  const r = await fetch(url, {
    headers: { "user-agent": UA, "referer": "https://www.tiktok.com/", "accept-language": "en" },
    redirect: "follow",
    signal: AbortSignal.timeout(15000),
  });
  if (!r.ok) throw new Error(`tiktok ${r.status}`);
  return kind === "json" ? r.json() : r.text();
}

// Whether a video is the author's (read off its own page). The owner's link is known; others are asked once.
const authorOf = new Map();
async function isAuthorsVideo(aweme) {
  if (aweme === AWEME || VIDEOS.includes(aweme)) return true;
  if (authorOf.has(aweme)) return authorOf.get(aweme) === AUTHOR_ID;
  if (!aReadToSpare()) throw Object.assign(new Error("busy"), { busy: true });
  const html = await tiktok(`https://www.tiktok.com/@${AUTHOR_NAME}/video/${aweme}`, "text");
  const m = html.match(/<script id="__UNIVERSAL_DATA_FOR_REHYDRATION__" type="application\/json">([\s\S]*?)<\/script>/);
  let author = null;
  if (m) {
    try {
      const scope = JSON.parse(m[1]).__DEFAULT_SCOPE__ || {};
      const detail = scope["webapp.reflow.video.detail"] || scope["webapp.video-detail"] || {};
      const item = (detail.itemInfo && detail.itemInfo.itemStruct) || {};
      if (String(item.id || "") === aweme) author = String((item.author && item.author.id) || "") || null;
    } catch { author = null; }
  }
  if (author) {
    if (authorOf.size > 2000) authorOf.clear();
    authorOf.set(aweme, author);
  }
  return author === AUTHOR_ID;
}

// The account's comment with one of the codes under the video: {cid, name} or null.
async function findComment(aweme, uid, codes) {
  let cursor = 0;
  for (let page = 0; page < PAGES; page++) {
    if (!aReadToSpare()) throw Object.assign(new Error("busy"), { busy: true });
    const j = await tiktok(`https://www.tiktok.com/api/comment/list/?aid=1988&aweme_id=${aweme}&count=50&cursor=${cursor}`, "json");
    const all = [];
    for (const c of j.comments || []) { all.push(c); for (const r of c.reply_comment || []) all.push(r); }
    for (const c of all) {
      const who = c.user || {};
      if (String(who.uid || "") !== uid) continue;
      const text = String(c.text || "").toLowerCase();
      if (codes.some((code) => text.includes(code))) return { cid: String(c.cid || ""), name: String(who.unique_id || "") };
    }
    if (!j.has_more) break;
    cursor = Number(j.cursor) || cursor + 50;
  }
  return null;
}

// ---- the endpoints -------------------------------------------------------------------------------------------------
async function settings(env) { return readJSON(env, "verify", { enforce: false }); }

export async function enforced(env) { return !!(await settings(env)).enforce; }

// Whether this request carries a live token for the account.
export async function verifiedRequest(request, env, uid) {
  const token = (request.headers.get("x-meowtok-verify") || "").trim();
  if (!/^[0-9a-f]{64}$/.test(token)) return false;
  const vt = await readJSON(env, "vt:" + uid, null);
  if (!vt || !Array.isArray(vt.tokens)) return false;
  const h = await sha256(token);
  return vt.tokens.some((t) => t && t.h === h);
}

async function ask(request, env, uid) {
  let body;
  try { body = await request.json(); } catch { body = {}; }
  body = body && typeof body === "object" ? body : {};
  const t = now();
  const doc = await readJSON(env, "vf:" + uid, { asks: [] });
  const asks = Array.isArray(doc.asks) ? doc.asks : [];
  let mine = isHolder(body.holder) ? asks.find((a) => a.holder === body.holder) : null;
  if (mine && !body.fresh && t - mine.made <= CODE_LIVES) {
    mine.tried = 0;   // the same phone gets its code back, as long as it lives (it may be in a comment already)
  } else if (mine) {
    mine.was = mine.code; mine.wasMade = mine.made;
    mine.code = newCode(); mine.made = t; mine.tried = 0; mine.last = 0;
  } else {
    mine = { holder: hex(random(16)), code: newCode(), made: t, tried: 0, last: 0 };
    asks.unshift(mine);
    asks.splice(ASKERS);
  }
  await env.BADGES.put("vf:" + uid, JSON.stringify({ asks }));
  return json({ code: mine.code, holder: mine.holder, until: mine.made + CODE_LIVES, aweme: AWEME, link: LINK, author: AUTHOR_NAME, videos: VIDEOS });
}

async function check(request, env, uid) {
  let body;
  try { body = await request.json(); } catch { body = {}; }
  body = body && typeof body === "object" ? body : {};
  if (!isHolder(body.holder)) return json({ error: "holder" }, 400);
  const t = now();
  const doc = await readJSON(env, "vf:" + uid, { asks: [] });
  const asks = Array.isArray(doc.asks) ? doc.asks : [];
  const mine = asks.find((a) => a.holder === body.holder);
  if (!mine) return json({ error: "ask first" }, 410);
  const codes = [];
  if (t - mine.made <= CODE_LIVES) codes.push(mine.code);
  if (mine.was && t - mine.wasMade <= CODE_LIVES) codes.push(mine.was);
  if (!codes.length) return json({ error: "expired" }, 410);
  if (mine.tried >= TRIES) return json({ error: "too many tries" }, 429);
  if (t - (mine.last || 0) < SPACING) return json({ error: "too often", wait: SPACING - (t - (mine.last || 0)) }, 429);
  mine.tried++; mine.last = t;
  await env.BADGES.put("vf:" + uid, JSON.stringify({ asks }));

  let aweme = AWEME, found = null;
  try {
    // the video the mod saw the comment go under, when it is the author's; else the owner's link
    if (isAweme(body.aweme) && body.aweme !== AWEME && await isAuthorsVideo(body.aweme)) aweme = body.aweme;
    found = await findComment(aweme, uid, codes);
    // a comment left under another of the author's videos while the mod sent the owner's one (or the other way round)
    if (!found && aweme !== AWEME) found = await findComment(AWEME, uid, codes).then((f) => f && { ...f, aweme: AWEME });
  } catch (e) {
    if (e.busy) return json({ error: "busy", wait: 20 }, 503);
    return json({ error: "tiktok did not answer" }, 502);
  }
  if (!found) return json({ error: "not found" }, 404);

  const token = hex(random(32));
  const vt = await readJSON(env, "vt:" + uid, { tokens: [] });
  const tokens = Array.isArray(vt.tokens) ? vt.tokens : [];
  tokens.unshift({ h: await sha256(token), at: t });
  tokens.splice(TOKENS);
  await env.BADGES.put("vt:" + uid, JSON.stringify({ tokens, name: found.name, at: t }));
  await env.BADGES.delete("vf:" + uid);   // every outstanding code for this account goes: it is verified now
  return json({ verified: true, token, cid: found.cid, aweme: found.aweme || aweme, name: found.name });
}

export async function handleVerify(request, env, path, isAdmin) {
  if (path === "/verify.json") {
    if (request.method === "GET") {
      const s = await settings(env);
      return json({ enforce: !!s.enforce, aweme: AWEME, link: LINK, author: AUTHOR_NAME, videos: VIDEOS });
    }
    if (request.method === "PUT") {
      if (!isAdmin(request)) return json({ error: "bad token" }, 401);
      let body;
      try { body = await request.json(); } catch { body = {}; }
      const s = { ...(await settings(env)), enforce: !!(body && body.enforce) };
      await env.BADGES.put("verify", JSON.stringify(s));
      return json({ ok: true, ...s });
    }
    return new Response("method not allowed", { status: 405 });
  }
  const m = path.match(/^\/verify\/(\d{1,30})(\/check)?$/);
  if (!m) return null;
  const uid = m[1];
  if (m[2]) return request.method === "POST" ? check(request, env, uid) : new Response("method not allowed", { status: 405 });
  if (request.method === "POST") return ask(request, env, uid);
  if (request.method === "GET") return json({ verified: await verifiedRequest(request, env, uid) });
  if (request.method === "DELETE") {
    if (!isAdmin(request)) return json({ error: "bad token" }, 401);
    await env.BADGES.delete("vt:" + uid);
    await env.BADGES.delete("vf:" + uid);
    return json({ ok: true });
  }
  return new Response("method not allowed", { status: 405 });
}
