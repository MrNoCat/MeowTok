// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// SkyTok Telegram bot (@SkyTok_Robot) — admin panel for the mod's badges, on the VPS next to server.mjs.
//
// Who is an admin
//   • The owner (OWNER_ID, pinned by Telegram user id — a username can change hands) always is.
//   • Anyone else becomes one only with the owner's yes: sending "<badge server token> @own_username" in a private
//     chat with the bot does NOT make an admin — the bot asks the owner (buttons «Выдать» / «Отказать»). The message
//     with the token is deleted at once; failed tries are limited per person and in total.
//   • The owner, in a private chat: «выдать админку @tg_username» (the person must have written to the bot once),
//     «админы» — the list with a «Отозвать» button per admin.
// Cards
//   • Inline mode, anywhere (groups, private chats with anyone): type «@SkyTok_Robot <TikTok id or @username>» and
//     pick the result — the message goes out «via @SkyTok_Robot»: nickname, @username · id, followers · likes ·
//     videos, bio, badges, and one button «⚙️ Значки». Inline mode must be on in @BotFather (/setinline).
//   • «/card <id or @username>» in a chat the bot is in; in the bot's private chat just the id / @username.
//   • Telegram shows a message's buttons to everyone — so the public card carries only «⚙️ Значки», which works
//     for the person who called the card and nobody else; it sends that person the full badge panel in their private
//     chat with the bot (the only place the grant buttons are shown). A grant / removal is announced in the chat of
//     the card for everyone: «@user получил значок саппортера SkyTok от небесного 💖».
// Badges are written to badges.json through the badge server on 127.0.0.1 (WRITE_TOKENS). Privileged grants
// (developer, friend, sweet, custom) are recorded as given by the file's "_owner" uid, the only granter the mod accepts for them.
// TikTok data: the public profile page (tiktok.com/@user, its embedded JSON); a numeric id through
// tiktok.com/share/user/<id>.
//
// Env: TELEGRAM_TOKEN, OWNER_ID (/etc/skytok/telegram-bot.env), WRITE_TOKENS (/etc/skytok/env),
//      BADGES_BASE (default http://127.0.0.1:8787), BADGES_PUBLIC (https://skytok.site), SKYTOK_DATA (/var/lib/skytok).
import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { spawn } from "node:child_process";
import dns from "node:dns";

// The VPS's IPv6 route to api.telegram.org / tiktok.com drops now and then («fetch failed» in the log): IPv4 first.
dns.setDefaultResultOrder("ipv4first");

const TOKEN = process.env.TELEGRAM_TOKEN || "";
if (!TOKEN) { console.error("TELEGRAM_TOKEN is not set"); process.exit(1); }
const API = `https://api.telegram.org/bot${TOKEN}`;
const WRITE_TOKENS = String(process.env.WRITE_TOKENS || "").split(",").map((t) => t.trim()).filter(Boolean);
if (!WRITE_TOKENS.length) { console.error("WRITE_TOKENS is not set"); process.exit(1); }
const OWNER_ID = String(process.env.OWNER_ID || "").trim();
if (!/^\d{5,15}$/.test(OWNER_ID)) { console.error("OWNER_ID is not set"); process.exit(1); }
const BADGES_BASE = process.env.BADGES_BASE || "http://127.0.0.1:8787";
const PUBLIC_BASE = process.env.BADGES_PUBLIC || "https://skytok.site";
const DATA = path.join(process.env.SKYTOK_DATA || "/var/lib/skytok", "telegram-bot");
const UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36";

// Catalog badges in the mod's display order (src/Features/Badges/CLDRegistry.m). "owner" is not offered: there is
// one owner, giving it to another account would only make that account look like the owner.
// 2.1.4 (owner): «Тестер» removed; «Жырный СкайТокер» — a joke badge the owner gives by hand.
const CATALOG = [
  ["developer", "Developer"], ["supporter", "Supporter"], ["old", "Олд"], ["bughunter", "Bug Hunter"],
  ["manager", "Менеджер"], ["helper", "Помощь в разработке"], ["idea", "Фишка-дел"], ["media", "Медийка"],
  ["friend", "Друг"], ["sweet", "Сладость"], ["zhyrny", "Жырный СкайТокер"],
];
// 2.1.7 (owner): «Медийка» — for people who make adverts and videos about SkyTok; any admin gives it.
// Only the owner gives these (the mod accepts them only as the owner's grants); an admin with a token gives the rest.
const OWNER_ONLY = new Set(["developer", "friend", "sweet", "zhyrny"]);
const TITLES = Object.fromEntries([["owner", "Owner"], ...CATALOG]);
// For the announcement: «получил значок <genitive>».
const GENITIVE = {
  developer: "разработчика", supporter: "саппортера", old: "олда", bughunter: "баг-хантера", tester: "тестера",
  manager: "менеджера", helper: "«Помощь в разработке»", idea: "«Фишка-дел»",
  friend: "«Друг»", sweet: "«Сладость»", zhyrny: "«Жырный СкайТокер»", media: "«Медийка»",
};
const EMOJI = { developer: "💻", supporter: "💖", old: "⏳", bughunter: "🐞", tester: "🧪", manager: "🛡", helper: "⚙️", idea: "💡", friend: "🤝", sweet: "🍬", zhyrny: "🍔", media: "🎬" };
const OWNER_LABEL = "небесного";   // «… от небесного» — the owner; other admins set theirs with «подпись …»
const isCustom = (bid) => /^c\d+$/.test(bid);

fs.mkdirSync(DATA, { recursive: true, mode: 0o700 });

// ---------- small helpers ----------
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const esc = (s) => String(s ?? "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
const num = (n) => Number(n || 0).toLocaleString("ru-RU").replace(/ | /g, " ");
function plural(n, one, few, many) {
  const a = Math.abs(n) % 100, b = a % 10;
  if (a > 10 && a < 20) return many;
  if (b > 1 && b < 5) return few;
  if (b === 1) return one;
  return many;
}
function sameToken(a, b) {
  const x = Buffer.from(String(a)), y = Buffer.from(String(b));
  return x.length === y.length && crypto.timingSafeEqual(x, y);
}
const tokenOK = (w) => WRITE_TOKENS.some((t) => sameToken(t, w));
const isOwner = (u) => !!u && String(u.id) === OWNER_ID;

// ---------- small JSON stores (atomic writes, owner-only files) ----------
function load(name, fallback) {
  try { return JSON.parse(fs.readFileSync(path.join(DATA, name), "utf8")); } catch { return fallback; }
}
function save(name, obj) {
  const f = path.join(DATA, name), tmp = f + ".tmp";
  fs.writeFileSync(tmp, JSON.stringify(obj, null, 1), { mode: 0o600 });
  fs.renameSync(tmp, f);
}
let admins = load("admins.json", {});        // tg id -> {username, at, by: "owner"|"token"|"approved", label?}
let users = load("users.json", {});          // tg id -> {username, name, at} — whoever wrote to the bot (for «выдать админку @…»)
let requests = load("requests.json", {});    // tg id -> {username, name, at} — waiting for the owner
let sessions = load("sessions.json", {});    // token -> {uid, summoner, pub: null|{inline}|{chat, msg}, news: [], at}

const isAdmin = (u) => !!u && (isOwner(u) || !!admins[String(u.id)]);
function rememberUser(u) {
  if (!u || u.is_bot) return;
  const id = String(u.id), name = [u.first_name, u.last_name].filter(Boolean).join(" ");
  const was = users[id], uname = String(u.username || "").toLowerCase();
  if (was && was.username === uname && was.name === name) return;
  users[id] = { username: uname, name, at: Math.floor(Date.now() / 1000) };
  save("users.json", users);
}
function labelOf(id) {
  id = String(id);
  if (admins[id]?.label) return admins[id].label;
  if (id === OWNER_ID) return OWNER_LABEL;
  const un = admins[id]?.username || users[id]?.username;
  return un ? "@" + un : "админа";
}
function newSession(s) {
  const t = crypto.randomBytes(6).toString("base64url");
  sessions[t] = { ...s, news: [], at: Date.now() };
  // keep the store small: a week, at most 800
  const keys = Object.keys(sessions).filter((k) => Date.now() - sessions[k].at < 7 * 864e5);
  sessions = Object.fromEntries(keys.slice(-800).map((k) => [k, sessions[k]]));
  save("sessions.json", sessions);
  return t;
}

// Failed logins: 5 per person per hour, 20 in total per hour (then everyone waits and the owner is told once).
const failed = new Map();
let failedAll = [], ownerWarned = 0;
function loginBlocked(id) {
  const now = Date.now();
  failedAll = failedAll.filter((t) => now - t < 3600e3);
  const mine = (failed.get(id) || []).filter((t) => now - t < 3600e3);
  failed.set(id, mine);
  return mine.length >= 5 || failedAll.length >= 20;
}
function noteFailure(id) {
  const now = Date.now();
  failed.set(id, [...(failed.get(id) || []), now]);
  failedAll.push(now);
  if (failedAll.length >= 20 && now - ownerWarned > 3600e3) {
    ownerWarned = now;
    send(OWNER_ID, "⚠️ За час 20 неудачных попыток войти в админку бота — вход закрыт на час.").catch(() => {});
  }
}

// ---------- Telegram ----------
// A network hiccup («fetch failed») is tried again (3 times, 0.6 / 1.8 s apart); an answer from Telegram is final.
async function retrying(fn, tries = 3) {
  for (let i = 0; ; i++) {
    try { return await fn(); } catch (err) {
      const net = err?.name === "TypeError" || /fetch failed|ECONN|ETIMEDOUT|EAI_AGAIN|socket|terminated/i.test(String(err?.message) + String(err?.cause?.code || ""));
      if (!net || i >= tries - 1) throw err;
      await sleep(600 * (i * 2 + 1));
    }
  }
}
async function tg(method, params = {}) {
  const r = await retrying(() => fetch(`${API}/${method}`, {
    method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(params),
    signal: AbortSignal.timeout(method === "getUpdates" ? 65000 : 20000),
  }), method === "getUpdates" ? 1 : 3);
  const j = await r.json().catch(() => ({}));
  if (!j.ok) throw new Error(`${method}: ${j.description || r.status}`);
  return j.result;
}
const NO_PREVIEW = { link_preview_options: { is_disabled: true } };
const send = (chat_id, text, extra = {}) => tg("sendMessage", { chat_id, text, parse_mode: "HTML", ...NO_PREVIEW, ...extra });
const answer = (cb, text, alert = false) => tg("answerCallbackQuery", { callback_query_id: cb.id, ...(text ? { text, show_alert: alert } : {}) }).catch(() => {});

// ---------- badge server ----------
async function getDoc(name) {
  const r = await retrying(() => fetch(`${BADGES_BASE}/${name}.json`, { headers: { "cache-control": "no-store" } }));
  if (!r.ok) throw new Error(`${name}.json: ${r.status}`);
  return r.json();
}
// 2.1.8: badges.json is written only over the version that was read (If-Match = its hash, from the server's ETag): if
// someone wrote in between, the server answers 412 and the edit is made again on the fresh document.
async function getBadgesTagged() {
  const r = await retrying(() => fetch(`${BADGES_BASE}/badges.json`, { headers: { "cache-control": "no-store" } }));
  if (!r.ok) throw new Error(`badges.json: ${r.status}`);
  return { doc: await r.json(), etag: r.headers.get("etag") || "" };
}
async function putBadges(doc, etag) {
  const r = await retrying(() => fetch(`${BADGES_BASE}/badges.json`, {
    method: "PUT", headers: { "content-type": "application/json", authorization: `Bearer ${WRITE_TOKENS[0]}`, ...(etag ? { "if-match": etag } : {}) },
    body: JSON.stringify(doc),
  }));
  if (r.status === 412) return false;
  if (!r.ok) throw new Error(`PUT badges.json: ${r.status} ${await r.text().catch(() => "")}`);
  return true;
}
function entryOf(doc, uid) {
  const e = doc[uid] && typeof doc[uid] === "object" ? doc[uid] : {};
  return { ...e, badges: Array.isArray(e.badges) ? [...e.badges] : [], grants: { ...(e.grants || {}) }, custom: { ...(e.custom || {}) } };
}
function grantRecord(doc) {
  const owner = String(doc._owner || "");
  const ownerName = (doc[owner] && doc[owner].name) || "nebeesny";
  return { by: owner, byName: ownerName, at: Math.floor(Date.now() / 1000) };
}
async function editEntry(uid, profile, fn) {
  for (let attempt = 0; attempt < 5; attempt++) {
    const { doc, etag } = await getBadgesTagged();
    const e = entryOf(doc, uid);
    if (profile?.uniqueId) e.name = profile.uniqueId.toLowerCase();
    if (profile?.nickname) e.nick = profile.nickname;
    fn(e, doc);
    doc[uid] = e;
    if (await putBadges(doc, etag)) return e;
  }
  throw new Error("badges.json keeps changing, try again");
}

// 2.1.7 (owner: «возможность через бота в тг выдавать «рекомендовано»»): the same record the mod's admin panel writes —
// rec.json through the badge server (PUT / DELETE /rec/<uid>, admins' token), shown in the profile as «✅ Рекомендовано».
async function recOf(uid) {
  try { const doc = await getDoc("rec"); return doc && typeof doc[uid] === "object" ? doc[uid] : null; } catch { return null; }
}
async function withRec(e, uid) { e._rec = await recOf(uid); return e; }
async function setRec(uid, on, body) {
  const r = await retrying(() => fetch(`${BADGES_BASE}/rec/${uid}`, {
    method: on ? "PUT" : "DELETE",
    headers: { "content-type": "application/json", authorization: `Bearer ${WRITE_TOKENS[0]}` },
    ...(on ? { body: JSON.stringify(body) } : {}),
  }));
  if (!r.ok) throw new Error(`${on ? "PUT" : "DELETE"} rec: ${r.status} ${await r.text().catch(() => "")}`);
}

// ---------- custom badge pictures (as the mod: centre square, 96×96 PNG, Pillow via stdin/stdout) ----------
const PNG_SCRIPT = `
import sys, io
from PIL import Image, ImageOps
Image.MAX_IMAGE_PIXELS = 40_000_000
im = Image.open(io.BytesIO(sys.stdin.buffer.read()))
im = ImageOps.exif_transpose(im).convert("RGBA")
w, h = im.size; s = min(w, h); x, y = (w - s) // 2, (h - s) // 2
im = im.crop((x, y, x + s, y + s)).resize((96, 96), Image.LANCZOS)
o = io.BytesIO(); im.save(o, "PNG", optimize=True); sys.stdout.buffer.write(o.getvalue())
`;
function toBadgePNG(input) {
  return new Promise((resolve, reject) => {
    const p = spawn("python3", ["-I", "-c", PNG_SCRIPT], { stdio: ["pipe", "pipe", "pipe"] });
    const out = [], err = [];
    const timer = setTimeout(() => { p.kill("SIGKILL"); reject(new Error("конвертация картинки зависла")); }, 20000);
    p.stdout.on("data", (d) => out.push(d));
    p.stderr.on("data", (d) => err.push(d));
    p.on("error", (e) => { clearTimeout(timer); reject(e); });
    p.on("close", (code) => {
      clearTimeout(timer);
      const png = Buffer.concat(out);
      if (code === 0 && png.length > 8) resolve(png);
      else reject(new Error("не удалось прочитать картинку" + (err.length ? ": " + Buffer.concat(err).toString().trim().split("\n").pop() : "")));
    });
    p.stdin.end(input);
  });
}
function imageFileOf(msg) {
  if (msg.photo?.length) return msg.photo[msg.photo.length - 1];
  if (msg.document && /^image\//.test(msg.document.mime_type || "")) return msg.document;
  return null;
}
async function setBadgeImage(uid, cid, file) {
  const f = await tg("getFile", { file_id: file.file_id });
  if ((f.file_size || 0) > 10 * 1024 * 1024) throw new Error("картинка больше 10 МБ");
  const r = await fetch(`https://api.telegram.org/file/bot${TOKEN}/${f.file_path}`);
  if (!r.ok) throw new Error(`Telegram не отдал файл (${r.status})`);
  const png = await toBadgePNG(Buffer.from(await r.arrayBuffer()));
  if (png.length > 128 * 1024) throw new Error("картинка после сжатия больше 128 КБ");
  const name = `${cid}-${Math.floor(Date.now() / 1000)}.png`;
  const up = await fetch(`${BADGES_BASE}/img/${name}`, {
    method: "PUT", headers: { "content-type": "image/png", authorization: `Bearer ${WRITE_TOKENS[0]}` }, body: png,
  });
  if (!up.ok) throw new Error(`сервер не принял картинку (${up.status})`);
  return editEntry(uid, cache.get(uid)?.profile, (en) => {
    if (!en.custom[cid]) throw new Error("этого кастомного значка уже нет");
    en.custom[cid] = { ...en.custom[cid], img: `${PUBLIC_BASE}/img/${name}` };
  });
}

// ---------- TikTok ----------
const cache = new Map();   // uid -> {profile, at}
async function fetchProfile(username) {
  const r = await retrying(() => fetch(`https://www.tiktok.com/@${encodeURIComponent(username)}`, {
    headers: { "user-agent": UA, "accept-language": "ru,en;q=0.8" }, redirect: "follow", signal: AbortSignal.timeout(9000),
  }), 2);
  if (!r.ok) return null;
  const html = await r.text();
  const m = html.match(/<script id="__UNIVERSAL_DATA_FOR_REHYDRATION__"[^>]*>([\s\S]*?)<\/script>/);
  if (!m) return null;
  let d;
  try { d = JSON.parse(m[1]).__DEFAULT_SCOPE__["webapp.user-detail"]; } catch { return null; }
  const u = d?.userInfo?.user, s1 = d?.userInfo?.stats || {}, s2 = d?.userInfo?.statsV2 || {};
  // statsV2 has the exact numbers (strings); stats is rounded («35800» for 35 755 likes).
  const stat = (...keys) => { for (const o of [s2, s1]) for (const k of keys) if (o[k] != null && o[k] !== "") return Number(o[k]) || 0; return 0; };
  if (!u?.id) return null;
  return {
    id: String(u.id), uniqueId: u.uniqueId || username, nickname: u.nickname || u.uniqueId || username,
    signature: /^no bio yet\.?$/i.test(String(u.signature || "").trim()) ? "" : (u.signature || ""),
    avatar: u.avatarThumb || u.avatarMedium || "",
    followers: stat("followerCount"), likes: stat("heartCount", "heart"), videos: stat("videoCount"), stats: true,
  };
}
async function usernameForId(id) {
  try {
    const r = await fetch(`https://www.tiktok.com/share/user/${id}`, { headers: { "user-agent": UA }, redirect: "manual", signal: AbortSignal.timeout(8000) });
    const m = (r.headers.get("location") || "").match(/tiktok\.com\/@([A-Za-z0-9._]+)/);
    if (m) return m[1];
  } catch {}
  for (const name of ["badges", "me"]) {
    try { const d = await getDoc(name); if (d[id]?.name) return d[id].name; } catch {}
  }
  return null;
}
async function resolve(query) {
  const q = String(query || "").trim().replace(/^@/, "");
  if (/^\d{5,25}$/.test(q)) {
    const hit = cache.get(q);
    if (hit && Date.now() - hit.at < 600e3) return { uid: q, profile: hit.profile };
    const name = await usernameForId(q);
    const p = name ? await fetchProfile(name).catch(() => null) : null;
    const profile = p && p.id === q ? p : (name ? { id: q, uniqueId: name, nickname: name, signature: "", stats: false } : null);
    cache.set(q, { profile, at: Date.now() });
    return { uid: q, profile };
  }
  if (/^[A-Za-z0-9._]{2,40}$/.test(q)) {
    for (const [uid, v] of cache) if (Date.now() - v.at < 600e3 && v.profile?.uniqueId?.toLowerCase() === q.toLowerCase()) return { uid, profile: v.profile };
    const p = await fetchProfile(q).catch(() => null);
    if (!p) return { uid: null, profile: null, notFound: q };
    cache.set(p.id, { profile: p, at: Date.now() });
    return { uid: p.id, profile: p };
  }
  return { uid: null, profile: null, bad: true };
}

// ---------- cards ----------
function badgeName(bid, e) { return isCustom(bid) ? `«${e.custom[bid]?.title || bid}»` : (TITLES[bid] || bid); }
function cardText(uid, p, e) {
  const lines = [`<b>${esc(p?.nickname || e.nick || e.name || "Аккаунт TikTok")}</b>`];
  const handle = p?.uniqueId || e.name;
  lines.push(`${handle ? `@${esc(handle)} · ` : ""}<code>${esc(uid)}</code>`);
  if (p?.stats) {
    lines.push(`${num(p.followers)} ${plural(p.followers, "подписчик", "подписчика", "подписчиков")} · ` +
      `${num(p.likes)} ${plural(p.likes, "лайк", "лайка", "лайков")} · ${num(p.videos)} видео`);
  } else lines.push("<i>Статистика недоступна</i>");
  if (p?.signature) lines.push("", esc(p.signature));
  const names = e.badges.map((b) => esc(badgeName(b, e)));
  lines.push("", names.length ? `Значки: ${names.join(", ")}` : "Значков нет.");
  if (e._rec) lines.push(`${e._rec.kind === "bad" ? "⛔ Не рекомендовано" : "✅ Рекомендовано"}${e._rec.reason ? `: «${esc(e._rec.reason)}»` : ""}`);
  return lines.join("\n");
}
async function profileFor(uid) { return cache.get(uid)?.profile ?? (await resolve(uid)).profile; }
const publicKeyboard = (summoner, uid) => ({ inline_keyboard: [[{ text: "⚙️ Значки", callback_data: `m:${summoner}:${uid}` }]] });

// ---------- the badge panel, in the chat of the card ----------
// Telegram has no «only you see this» messages for bots: the panel is an ordinary message in the same chat, marked
// for its owner; its buttons work only for the person who called the card (everyone else gets «не для тебя»), and
// «✅ Готово» deletes it. Where the bot cannot post (an inline card in a chat the bot is not in), the card itself turns
// into the panel until «Готово». Grants are announced as separate messages wherever the bot can post.
//
// session token -> {uid, summoner, chat|null, panel: msg id|null, card: {chat,msg}|{inline}|null, inlinePanel: bool, news:[], at}
function who(id) {
  const un = users[String(id)]?.username || admins[String(id)]?.username;
  return un ? "@" + esc(un) : "вызвавшего";
}
function panelText(s, p, e, token) {
  const st = token && pendingFor(token);
  return `🔒 <b>Панель значков</b> · кнопки работают только у ${who(s.summoner)}\n\n` + cardText(s.uid, p, e) +
    (st?.inPanel ? "\n\n" + stepText(st) : "");
}
function panelKeyboard(token, e) {
  const st = pendingFor(token);
  if (st?.choose) return { inline_keyboard: [
    [{ text: "📦 Пустой — настроит сам(а)", callback_data: `ce:${token}` }],
    [{ text: "✏️ Настроить сейчас", callback_data: `cn:${token}` }],
    [{ text: "↩️ Назад", callback_data: `q:${token}` }],
  ] };
  if (st?.inPanel) return { inline_keyboard: [
    ...(st.step === "title" ? [] : [[{ text: st.step === "desc" ? "⏭ Без описания" : "⏭ Без картинки", callback_data: `x:${token}` }]]),
    [{ text: "✖️ Отмена", callback_data: `q:${token}` }],
  ] };
  const rows = [], have = new Set(e.badges);
  const btns = CATALOG.map(([bid, title]) => ({ text: `${have.has(bid) ? "✅" : "▫️"} ${title}`, callback_data: `g:${token}:${bid}` }));
  for (let i = 0; i < btns.length; i += 2) rows.push(btns.slice(i, i + 2));
  for (const bid of e.badges.filter(isCustom)) {
    const t = String(e.custom[bid]?.title || bid).slice(0, 22);
    rows.push([{ text: `✅ «${t}»`, callback_data: `g:${token}:${bid}` },
      { text: e.custom[bid]?.img ? "🖼 Сменить картинку" : "🖼 Картинка", callback_data: `p:${token}:${bid}` }]);
  }
  // 2.1.17 (owner: «убери возможность отдельно выдавать рамку «Ангельское свечение», она идёт в комплект бейджу
  // Саппортера»; «добавь «не рекомендовано»»): no frame button any more; recommended / not recommended side by side.
  const bad = e._rec && e._rec.kind === "bad";
  rows.push([{ text: `${e._rec && !bad ? "✅" : "▫️"} 👍 Рекомендовано`, callback_data: `rc:${token}` },
    { text: `${bad ? "✅" : "▫️"} ⛔ Не рекомендовано`, callback_data: `nr:${token}` }]);
  rows.push([{ text: "➕ Кастомный значок", callback_data: `c:${token}` }, { text: "🔄 Обновить", callback_data: `r:${token}` }]);
  rows.push([{ text: "✅ Готово", callback_data: `d:${token}` }]);
  return { inline_keyboard: rows };
}
const cardTarget = (c) => c?.inline ? { inline_message_id: c.inline } : c ? { chat_id: c.chat, message_id: c.msg } : null;
const newsText = (s) => (s.inlinePanel && s.news?.length ? "\n\n" + s.news.join("\n") : "");

async function drawPanel(s, token, e) {
  const p = await profileFor(s.uid);
  if (!e) e = entryOf(await getDoc("badges"), s.uid);
  if (!("_rec" in e)) await withRec(e, s.uid);
  const target = s.inlinePanel ? cardTarget(s.card) : { chat_id: s.chat, message_id: s.panel };
  if (!target) return;
  await tg("editMessageText", { ...target, text: panelText(s, p, e, token), parse_mode: "HTML", ...NO_PREVIEW, reply_markup: panelKeyboard(token, e) })
    .catch((err) => { if (!/not modified/.test(err.message)) throw err; });
}
// The public card shows the badges as they are now (and, only where the bot cannot post, the latest grants).
async function drawCard(s, e) {
  const t = cardTarget(s.card);
  if (!t) return;
  const p = await profileFor(s.uid);
  if (!e) e = entryOf(await getDoc("badges"), s.uid);
  if (!("_rec" in e)) await withRec(e, s.uid);
  await tg("editMessageText", { ...t, text: cardText(s.uid, p, e) + newsText(s), parse_mode: "HTML", ...NO_PREVIEW,
    reply_markup: publicKeyboard(s.summoner, s.uid) }).catch((err) => { if (!/not modified/.test(err.message)) console.error("card:", err.message); });
}
async function openPanel(chat, replyTo, s) {
  const token = newSession(s);
  const sess = sessions[token];
  if (sess.inlinePanel) { await drawPanel(sess, token); return token; }
  const p = await profileFor(sess.uid);
  const e = await withRec(entryOf(await getDoc("badges"), sess.uid), sess.uid);
  const m = await send(chat, panelText(sess, p, e), { reply_markup: panelKeyboard(token, e),
    ...(replyTo ? { reply_parameters: { message_id: replyTo, allow_sending_without_reply: true } } : {}) });
  sess.panel = m.message_id;
  save("sessions.json", sessions);
  return token;
}
async function closePanel(token) {
  const s = sessions[token];
  if (!s) return;
  if (s.inlinePanel) await drawCard(s);                                           // the card comes back
  else if (s.chat && s.panel) await tg("deleteMessage", { chat_id: s.chat, message_id: s.panel }).catch(() => {});
  dropPending(token);
  delete sessions[token];
  save("sessions.json", sessions);
}

// «@user получил значок саппортера SkyTok от небесного 💖» — its own message in the chat; where the bot cannot post,
// the line goes into the (inline) card.
async function announce(s, line) {
  if (s.chat) { await send(s.chat, line).catch((err) => console.error("announce:", err.message)); return; }
  s.news = [...(s.news || []), line].slice(-3);
  save("sessions.json", sessions);
}
function grantLine(s, uid, e, bid, added, profile) {
  const name = profile?.uniqueId || e.name;
  const whoTT = name ? `@${esc(name)}` : `<code>${esc(uid)}</code>`;
  const what = isCustom(bid) ? `«${esc(e.custom[bid]?.title || "кастомный")}»` : esc(GENITIVE[bid] || TITLES[bid] || bid);
  const emoji = isCustom(bid) ? "✨" : (EMOJI[bid] || "🎉");
  return added ? `${whoTT} получил значок ${what} SkyTok от ${esc(labelOf(s.summoner))} ${emoji}`
               : `${whoTT} больше не носит значок ${what} SkyTok`;
}

// Cards sent «via @SkyTok_Robot» into chats the bot is in arrive here as ordinary messages: remember their chat, so
// the panel and the announcements of that card can go into the same chat.
const viaCards = new Map();   // `${summoner}:${uid}` -> {chat, msg, at}
function noteViaCard(msg) {
  for (const row of msg.reply_markup?.inline_keyboard || [])
    for (const btn of row) {
      const m = String(btn.callback_data || "").match(/^m:(\d+):(\d+)$/);
      if (m) viaCards.set(`${m[1]}:${m[2]}`, { chat: msg.chat.id, msg: msg.message_id, at: Date.now() });
    }
  for (const [k, v] of viaCards) if (Date.now() - v.at > 6 * 3600e3) viaCards.delete(k);
}

// ---------- custom badge dialog ----------
// «➕ Кастомный значок» turns the panel into a choice: an EMPTY custom badge (the person names it and picks the picture
// in SkyTok themselves — the mod lets the wearer edit it later), or «настроить сейчас». Set up now, the panel itself
// shows each step (name → description → picture); the admin just sends it into the chat and the bot deletes that
// message the moment it arrives, so nothing of it stays in the chat (Telegram cannot hide a message from the other
// members — deleting it at once is the closest; in a group the bot needs the «delete messages» right for this).
// Where the panel is the inline card (the bot is not in that chat), the questions go to the private chat with the bot.
const pending = new Map();   // `${chat}:${user}` -> {token, chat, user, step: title|desc|img, choose?, inPanel, title?, desc?, at, cleanup:[msg ids]}
function pendingFor(token) { for (const v of pending.values()) if (v.token === token) return v; return null; }
function stepText(st) {
  const done = [st.title && `название «${esc(st.title)}»`, st.desc && `описание «${esc(st.desc.slice(0, 60))}»`].filter(Boolean).join(", ");
  const head = `✏️ <b>Новый кастомный значок</b>${done ? ` — ${done}` : ""}\n`;
  if (st.step === "title") return head + "Шаг 1/3: отправь в этот чат <b>название</b> (до 32 символов). Сообщение бот сразу удалит.";
  if (st.step === "desc") return head + "Шаг 2/3: отправь <b>описание</b> (до 200 символов) — или «⏭ Без описания».";
  return head + "Шаг 3/3: отправь <b>фото</b> (обрежу по центру до квадрата) — или «⏭ Без картинки».";
}
function deletePrompt(st) {
  for (const id of st.cleanup || []) tg("deleteMessage", { chat_id: st.chat, message_id: id }).catch(() => {});
  st.cleanup = [];
}
async function ask(st, userId, text) {
  const body = st.chat < 0 ? `${who(userId)}, ${text}` : text.charAt(0).toUpperCase() + text.slice(1);
  const m = await send(st.chat, body, { reply_markup: { force_reply: true, selective: true } });
  st.promptId = m.message_id;
  st.cleanup = [...(st.cleanup || []), m.message_id];
  st.at = Date.now();
  pending.set(`${st.chat}:${userId}`, st);
}
function dropPending(token) { for (const [k, v] of pending) if (v.token === token) { pending.delete(k); deletePrompt(v); } }
// The «➕» button: the choice, shown in the panel.
async function startCustom(token, userId) {
  const s = sessions[token];
  dropPending(token);
  const chat = s.chat && !s.inlinePanel ? s.chat : userId;
  pending.set(`${chat}:${userId}`, { token, chat, user: userId, step: "title", choose: true, inPanel: chat === s.chat, at: Date.now(), cleanup: [] });
  await drawPanel(s, token);
}
// «📦 Пустой»: created at once with a placeholder name; the wearer sets it up in SkyTok.
async function createCustom(s, token, { title, desc }) {
  const cid = `c${Date.now()}`;
  const profile = cache.get(s.uid)?.profile;
  const e = await editEntry(s.uid, profile, (en, doc) => {
    en.custom[cid] = { title, desc };
    if (!en.badges.includes(cid)) en.badges.push(cid);
    en.grants[cid] = grantRecord(doc);
  });
  console.log(`custom ${cid} -> ${s.uid} by tg ${s.summoner}`);
  await announce(s, grantLine(s, s.uid, e, cid, true, profile));
  return { cid, e };
}
// «✏️ Настроить сейчас»: the steps, in the panel (or in private when the panel is an inline card).
async function beginSetup(token, userId) {
  const s = sessions[token], st = pendingFor(token);
  if (!st) return;
  st.choose = false; st.at = Date.now();
  if (st.inPanel) return drawPanel(s, token);
  const p = cache.get(s.uid)?.profile;
  await ask(st, userId, `название кастомного значка для ${p?.uniqueId ? "@" + esc(p.uniqueId) : "<code>" + s.uid + "</code>"} (до 32 символов).`);
}
// The last step done (or skipped): the badge is created with everything at once.
async function finishSetup(st, file) {
  const s = sessions[st.token];
  pending.delete(`${st.chat}:${st.user}`);
  deletePrompt(st);
  let { cid, e } = await createCustom(s, st.token, { title: st.title, desc: st.desc || "" });
  if (file) {
    tg("sendChatAction", { chat_id: st.chat, action: "upload_photo" }).catch(() => {});
    e = await setBadgeImage(s.uid, cid, file).catch((err) => { console.error("custom img:", err.message); return e; });
  }
  await drawPanel(s, st.token, e).catch(() => {});
  if (!s.inlinePanel) await drawCard(s, e);
  if (!st.inPanel) send(st.chat, `Готово: значок «${esc(st.title)}» выдан.`).catch(() => {});
}
async function nextStep(st, msg) {
  if (st.step === "desc") {
    st.step = "img"; st.at = Date.now();
    if (st.inPanel) return drawPanel(sessions[st.token], st.token);
    return ask(st, msg?.from?.id ?? st.user, `фото для значка «${esc(st.title)}» (обрежу по центру до квадрата). «-» — без картинки.`);
  }
  if (st.step === "img") return finishSetup(st, null);
}
// Picture of an EXISTING custom badge («🖼 Картинка» in the panel): the old reply-to-question way.
async function askImage(token, userId, cid, title, chat) {
  await ask({ token, chat, user: userId, step: "img", cid, title, existing: true }, userId,
    `пришли фото для значка «${esc(title)}» ответом на это сообщение (обрежу по центру до квадрата). «-» — без картинки.`);
}
async function continueCustom(msg) {
  const key = `${msg.chat.id}:${msg.from.id}`, st = pending.get(key);
  if (!st || st.choose) return false;
  const s = sessions[st.token];
  if (!s || Date.now() - st.at > 600e3) { pending.delete(key); return false; }
  const priv = msg.chat.type === "private";
  // In a group: the panel steps take any message of the admin; the old questions only replies to them.
  if (!priv && !st.inPanel && msg.reply_to_message?.message_id !== st.promptId) return false;
  const text = String(msg.text || msg.caption || "").trim();
  const file = imageFileOf(msg);
  if (text.startsWith("/")) return false;
  // Gone from the chat at once (needs the delete right in a group; in private the bot may always delete).
  tg("deleteMessage", { chat_id: msg.chat.id, message_id: msg.message_id }).catch(() => { st.cleanup.push(msg.message_id); });
  if (st.step === "rec" || st.step === "notrec") {   // 2.1.7: the reason of a recommendation («-» — without one); 2.1.17: or of «не рекомендовано»
    if (!text) return true;
    pending.delete(key);
    deletePrompt(st);
    const bad = st.step === "notrec";
    const reason = text === "-" ? "" : text.slice(0, 140);
    const doc = await getDoc("badges");
    const owner = isOwner(msg.from);
    await setRec(s.uid, true, { reason, kind: bad ? "bad" : "good", byName: owner ? grantRecord(doc).byName : labelOf(msg.from.id), by: owner ? grantRecord(doc).by : "" });
    console.log(`+${bad ? "notrec" : "rec"} -> ${s.uid} by tg ${msg.from.id}`);
    const profile = cache.get(s.uid)?.profile;
    const e = await withRec(entryOf(doc, s.uid), s.uid);
    const name = profile?.uniqueId || e.name;
    await announce(s, bad ? `${name ? `@${esc(name)}` : `<code>${esc(s.uid)}</code>`} отмечен в SkyTok как не рекомендуемый ⛔`
                          : `${name ? `@${esc(name)}` : `<code>${esc(s.uid)}</code>`} теперь рекомендован в SkyTok от ${esc(labelOf(s.summoner))} ✅`);
    await drawPanel(s, st.token, e).catch(() => {});
    if (!s.inlinePanel) await drawCard(s, e);
    return true;
  }
  if (st.existing) {   // a picture for a badge that already exists
    if (!file && text !== "-") return true;
    pending.delete(key);
    if (file) {
      tg("sendChatAction", { chat_id: msg.chat.id, action: "upload_photo" }).catch(() => {});
      const e = await setBadgeImage(s.uid, st.cid, file);
      await drawPanel(s, st.token, e).catch(() => {});
      if (!s.inlinePanel) await drawCard(s, e);
    }
    deletePrompt(st);
    return true;
  }
  if (st.step === "img") {
    if (file) return finishSetup(st, file).then(() => true);
    if (text === "-") return finishSetup(st, null).then(() => true);
    return true;   // waiting for a photo
  }
  if (!text) return true;
  if (st.step === "title") {
    st.title = text.slice(0, 32);
    st.step = "desc"; st.at = Date.now();
    if (st.inPanel) await drawPanel(s, st.token);
    else await ask(st, msg.from.id, `описание значка «${esc(st.title)}» (или «-», чтобы без описания).`);
    return true;
  }
  st.desc = text === "-" ? "" : text.slice(0, 200);
  await nextStep(st, msg);
  return true;
}

// ---------- admins: login with the owner's approval, owner commands ----------
async function handleLogin(msg, text) {
  const words = text.split(/\s+/).filter(Boolean);
  const userWord = words.find((w) => w.startsWith("@"));
  const tokenWords = words.filter((w) => !w.startsWith("@"));
  if (!userWord || !tokenWords.length) return send(msg.chat.id, "Чтобы попросить доступ к админке, пришли одним сообщением: <code>токен @свой_юзернейм</code>.");
  const id = String(msg.from.id);
  if (loginBlocked(id)) return send(msg.chat.id, "Слишком много попыток. Попробуй через час.");
  tg("deleteMessage", { chat_id: msg.chat.id, message_id: msg.message_id }).catch(() => {});   // the token must not stay in the chat
  const real = String(msg.from.username || "").toLowerCase();
  if (!real) return send(msg.chat.id, "Нужен юзернейм в Telegram — задай его в настройках и попробуй снова.");
  if (!tokenWords.some(tokenOK) || userWord.slice(1).toLowerCase() !== real) {
    noteFailure(id);
    console.log(`login refused for tg ${id} (@${real})`);
    return send(msg.chat.id, "Не подошло: неверный токен или юзернейм.");
  }
  if (isAdmin(msg.from)) return send(msg.chat.id, "Ты уже админ.");
  if (requests[id]) return send(msg.chat.id, "Запрос уже у владельца — дождись ответа.");
  requests[id] = { username: real, name: users[id]?.name || "", at: Math.floor(Date.now() / 1000) };
  save("requests.json", requests);
  console.log(`admin request: tg ${id} (@${real})`);
  await send(OWNER_ID, `🔐 @${esc(real)} (${esc(requests[id].name || "без имени")}, id <code>${id}</code>) ввёл верный токен сервера значков. Выдать ему админку бота?`,
    { reply_markup: { inline_keyboard: [[{ text: "✅ Выдать", callback_data: `ap:${id}` }, { text: "❌ Отказать", callback_data: `dn:${id}` }]] } });
  return send(msg.chat.id, "Токен верный. Запрос отправлен владельцу — когда он ответит, бот напишет.");
}
function adminsListMarkup() {
  const rows = [];
  for (const [id, a] of Object.entries(admins)) {
    if (id === OWNER_ID) continue;
    rows.push([{ text: `Отозвать @${a.username || id}`, callback_data: `rv:${id}` }]);
  }
  return { inline_keyboard: rows };
}
function adminsListText() {
  const how = { owner: "выдал владелец", approved: "по токену, одобрил владелец", token: "по токену" };
  const lines = [`👑 Владелец: ${esc(users[OWNER_ID]?.username ? "@" + users[OWNER_ID].username : OWNER_ID)}`];
  const rest = Object.entries(admins).filter(([id]) => id !== OWNER_ID);
  if (!rest.length) lines.push("", "Других админов нет.");
  for (const [id, a] of rest) {
    const at = a.at ? new Date(a.at * 1000).toLocaleDateString("ru-RU") : "?";
    lines.push(`• @${esc(a.username || "?")} — id <code>${id}</code>, с ${at}, ${how[a.by] || a.by || "?"}`);
  }
  return lines.join("\n");
}
async function grantAdminByUsername(msg, uname) {
  uname = uname.replace(/^@/, "").toLowerCase();
  if (!/^[a-z0-9_]{4,32}$/.test(uname)) return send(msg.chat.id, "Напиши так: <code>выдать админку @юзернейм</code>");
  const id = Object.keys(users).find((k) => users[k].username === uname);
  if (!id) return send(msg.chat.id, `Не знаю @${esc(uname)}: пусть сначала напишет боту /start (Telegram не даёт боту найти человека по юзернейму).`);
  if (isAdmin({ id })) return send(msg.chat.id, `@${esc(uname)} уже админ.`);
  admins[id] = { username: uname, at: Math.floor(Date.now() / 1000), by: "owner" };
  delete requests[id];
  save("admins.json", admins); save("requests.json", requests);
  console.log(`admin granted by owner: tg ${id} (@${uname})`);
  send(id, "Владелец выдал тебе админку SkyTok-бота. /start — как пользоваться.").catch(() => {});
  return send(msg.chat.id, `Готово: @${esc(uname)} теперь админ.`);
}

// ---------- updates ----------
let botName = "", botId = 0;
const HELP_ADMIN = () => "Админ-панель открыта.\n" +
  `• В любом чате, даже в личке с кем-то: напиши <code>@${esc(botName)} ID или @юзернейм</code> и выбери карточку — она уйдёт «с помощью @${esc(botName)}». ` +
  "Под ней «⚙️ Значки»: работает только у тебя и открывает панель прямо в этом чате (кнопки — только твои), «✅ Готово» её убирает. " +
  "Выдача и снятие значка объявляются в чате отдельным сообщением. Если бота нет в том чате, панелью на время становится сама карточка.\n" +
  "• Здесь можно просто прислать ID или @юзернейм TikTok.\n" +
  "• <code>подпись текст</code> — как тебя назвать в объявлениях («… от небесного»).\n" +
  "/logout — выйти.";
const HELP_OWNER = () => HELP_ADMIN() + "\n\nВладельцу:\n• <code>выдать админку @юзернейм</code>\n• <code>админы</code> — список и отзыв." +
  "\n• <code>/unlink @юзернейм</code> — отвязать его Telegram от аккаунта Sky Patcher";

// ---------- Sky Patcher accounts (2.1.21, owner 24.11: «привязать телеграм: тебя перекинет в бота, он предложит
// «привязать аккаунт?» … я могу в бота ввести юзернейм телеграм и выдать бета-тест, только если привязан тг»). The account
// server is server/vps/accounts.mjs on this machine; the bot calls it with a badge server token from localhost.
const BACK_TO_PATCHER = { inline_keyboard: [[{ text: "Вернуться в Sky Patcher", url: `${PUBLIC_BASE}/open/patcher?to=account` }]] };
async function accounts(method, pathname, body) {
  const r = await retrying(() => fetch(`${BADGES_BASE}/account/${pathname}`, {
    method, headers: { authorization: `Bearer ${WRITE_TOKENS[0]}`, "content-type": "application/json" },
    body: body ? JSON.stringify(body) : undefined, signal: AbortSignal.timeout(15000),
  }));
  return { status: r.status, json: await r.json().catch(() => ({})) };
}

async function startLink(msg, code) {
  const { status, json } = await accounts("GET", `bot/tglink/${code}`);
  if (status !== 200) return send(msg.chat.id, "Ссылка устарела. Нажми «Привязать Telegram» в Sky Patcher ещё раз.");
  return send(msg.chat.id, `Привязать этот Telegram к аккаунту Sky Patcher <b>@${esc(json.handle)}</b>?\n\nЕго увидят в твоём профиле в патчере и в SkyTok. Скрыть можно в настройках.`,
    { reply_markup: { inline_keyboard: [[{ text: "✅ Привязать", callback_data: `tl:${code}` }, { text: "Отмена", callback_data: "tx" }]] } });
}

async function confirmLink(cb, code) {
  const { status, json } = await accounts("POST", `bot/tglink/${code}`,
    { tg_id: String(cb.from.id), tg_username: cb.from.username || "", tg_name: [cb.from.first_name, cb.from.last_name].filter(Boolean).join(" ") });
  const ok = status === 200;
  console.log(`tg link ${cb.from.id} → ${ok ? json.uid : status}`);
  await tg("editMessageText", { chat_id: cb.message.chat.id, message_id: cb.message.message_id,
    text: ok ? `Готово: Telegram привязан к <b>@${esc(json.handle)}</b>.` : "Ссылка устарела. Нажми «Привязать Telegram» в Sky Patcher ещё раз.",
    parse_mode: "HTML", ...(ok ? { reply_markup: BACK_TO_PATCHER } : {}) }).catch(() => {});
  return answer(cb, ok ? "Привязано" : "Устарело");
}

function tgTarget(raw) {
  const v = String(raw || "").trim().replace(/^@+/, "");
  if (/^\d{3,20}$/.test(v)) return { tg_id: v };
  if (/^[A-Za-z0-9_]{3,40}$/.test(v)) return { tg_username: v };
  return null;
}

// 2.1.46 (owner via Sky Patcher, 27.11): the beta goes by the supporter badge and a verified account now; /beta is gone
// (the account server has no bot/beta any more).

async function unlinkTg(msg, raw) {
  const target = tgTarget(raw);
  if (!target) return send(msg.chat.id, "Напиши: <code>/unlink @юзернейм</code>");
  const { status, json } = await accounts("POST", "bot/unlink", target);
  const name = target.tg_username ? "@" + target.tg_username : target.tg_id;
  if (status === 404) return send(msg.chat.id, `${esc(name)} не привязан к Sky Patcher.`);
  if (status !== 200) return send(msg.chat.id, `Ошибка сервера: ${status}`);
  return send(msg.chat.id, `Telegram ${esc(name)} отвязан от @${esc(json.handle)}.`);
}

async function onMessage(msg) {
  if (msg?.via_bot?.id === botId) { noteViaCard(msg); return; }   // a card sent «via @SkyTok_Robot» into a chat the bot is in
  if (!msg?.from || msg.from.is_bot) return;
  const priv = msg.chat.type === "private";
  if (priv) rememberUser(msg.from);
  const text = String(msg.text || "").trim();
  if (isAdmin(msg.from) && await continueCustom(msg)) return;   // answers to the custom badge questions (any chat)

  // «/card <query>» (or /card@bot) in a chat the bot is in. Everything else in groups is ignored.
  const cmd = text.match(/^\/card(?:@(\w+))?(?:\s+(\S+))?/i);
  if (cmd && (!cmd[1] || cmd[1].toLowerCase() === botName.toLowerCase())) {
    if (!isAdmin(msg.from)) return priv ? send(msg.chat.id, "Нет доступа. Пришли <code>токен @юзернейм</code>, чтобы попросить его у владельца.") : undefined;
    if (!cmd[2]) return send(msg.chat.id, "Напиши: <code>/card ID или @юзернейм</code>", { reply_to_message_id: msg.message_id });
    return postCard(msg, cmd[2]);
  }
  if (!priv) return;

  const low = text.toLowerCase();
  const link = text.match(/^\/start\s+link_([a-z0-9]{16})$/);
  if (link) return startLink(msg, link[1]);
  if (low === "/start" || low.startsWith("/start ") || low === "/help") {
    return send(msg.chat.id, isOwner(msg.from) ? HELP_OWNER() : isAdmin(msg.from) ? HELP_ADMIN()
      : "Это админ-панель значков SkyTok. Чтобы попросить доступ, пришли одним сообщением токен сервера значков и свой юзернейм в Telegram:\n<code>токен @юзернейм</code>\nДоступ выдаёт владелец.");
  }
  if (low === "/logout") {
    if (isOwner(msg.from)) return send(msg.chat.id, "Владелец остаётся админом всегда.");
    delete admins[String(msg.from.id)]; save("admins.json", admins);
    return send(msg.chat.id, "Вышел из админ-панели.");
  }
  if (isOwner(msg.from)) {
    const g = text.match(/^(?:выдать\s+админку|\/grant)\s+(@?\S+)/i);
    if (g) return grantAdminByUsername(msg, g[1]);
    if (/^(админы|\/admins)$/i.test(text)) return send(msg.chat.id, adminsListText(), { reply_markup: adminsListMarkup() });
    const ul = text.match(/^(?:\/unlink|отвязать)(?:@\w+)?(?:\s+(\S+))?$/i);
    if (ul) return unlinkTg(msg, ul[1]);
  }
  if (isAdmin(msg.from)) {
    const sig = text.match(/^подпись\s+(.{1,40})$/i);
    if (sig) {
      const id = String(msg.from.id);
      admins[id] = { ...(admins[id] || { username: String(msg.from.username || "").toLowerCase(), at: Math.floor(Date.now() / 1000), by: "owner" }), label: sig[1].trim() };
      save("admins.json", admins);
      return send(msg.chat.id, `В объявлениях: «… от ${esc(sig[1].trim())}».`);
    }
    const q = text.split(/\s+/)[0];
    if (!q) return;
    // A card right here: the panel itself (this chat is private — only the admin sees it).
    const { uid, profile, notFound, bad } = await resolve(q);
    if (bad) return send(msg.chat.id, "Пришли ID аккаунта TikTok или @юзернейм.");
    if (!uid) return send(msg.chat.id, `Не нашёл @${esc(notFound)} в TikTok.`);
    cache.set(uid, { profile, at: Date.now() });
    return openPanel(msg.chat.id, null, { uid, summoner: String(msg.from.id), chat: msg.chat.id, panel: null, card: null, inlinePanel: false });
  }
  return handleLogin(msg, text);
}

// A public card in a chat the bot is in (/card): «⚙️ Значки» opens the panel in private.
async function postCard(msg, query) {
  const { uid, profile, notFound, bad } = await resolve(query);
  if (bad) return send(msg.chat.id, "Пришли ID аккаунта TikTok или @юзернейм.", { reply_to_message_id: msg.message_id });
  if (!uid) return send(msg.chat.id, `Не нашёл @${esc(notFound)} в TikTok.`, { reply_to_message_id: msg.message_id });
  const e = await withRec(entryOf(await getDoc("badges"), uid), uid);
  return send(msg.chat.id, cardText(uid, profile, e), { reply_markup: publicKeyboard(String(msg.from.id), uid) });
}

// Inline mode: «@SkyTok_Robot <query>» anywhere → a card sent «via @SkyTok_Robot».
const latestInline = new Map();   // tg id -> latest inline query id (older answers are dropped)
async function onInline(q) {
  rememberUser(q.from);
  latestInline.set(String(q.from.id), q.id);
  const reply = (results, extra = {}) => tg("answerInlineQuery", { inline_query_id: q.id, results, cache_time: 0, is_personal: true, ...extra }).catch(() => {});
  if (!isAdmin(q.from)) return reply([], { button: { text: "Нет доступа к админке SkyTok", start_parameter: "access" } });
  const query = String(q.query || "").trim().split(/\s+/)[0] || "";
  const ready = /^@?[A-Za-z0-9._]{2,40}$/.test(query) && !(/^\d+$/.test(query) && query.length < 6);
  if (!ready) return reply([], { button: { text: "Напиши ID или @юзернейм TikTok", start_parameter: "help" } });
  const { uid, profile } = await resolve(query);
  if (latestInline.get(String(q.from.id)) !== q.id) return;   // the person kept typing
  if (!uid) return reply([], { button: { text: `Не нашёл ${query} в TikTok`, start_parameter: "help" } });
  const e = entryOf(await getDoc("badges"), uid);
  const handle = profile?.uniqueId || e.name;
  const desc = [handle ? "@" + handle : uid, profile?.stats ? `${num(profile.followers)} подписчиков` : null,
    e.badges.length ? `значки: ${e.badges.map((b) => badgeName(b, e)).join(", ")}` : "значков нет"].filter(Boolean).join(" · ");
  reply([{
    type: "article", id: `u${uid}`.slice(0, 64), title: profile?.nickname || handle || uid, description: desc.slice(0, 200),
    ...(profile?.avatar ? { thumbnail_url: profile.avatar } : {}),
    input_message_content: { message_text: cardText(uid, profile, e), parse_mode: "HTML", ...NO_PREVIEW },
    reply_markup: publicKeyboard(String(q.from.id), uid),
  }]);
}

async function onCallback(cb) {
  rememberUser(cb.from);
  const [kind, a, b] = String(cb.data || "").split(":");
  const me = String(cb.from.id);

  // 2.1.21: linking a Telegram to a Sky Patcher account — the person who pressed is the Telegram that gets linked.
  if (kind === "tl" && /^[a-z0-9]{16}$/.test(a || "")) return confirmLink(cb, a);
  if (kind === "tx") {
    await tg("editMessageText", { chat_id: cb.message.chat.id, message_id: cb.message.message_id, text: "Отменено." }).catch(() => {});
    return answer(cb);
  }

  // 2.1.9: a device asks for an account's badge binding (POST /rebind/<uid> from the mod); any admin decides.
  if (kind === "rb" || kind === "rx") {
    if (!isAdmin(cb.from)) return answer(cb, "Только для админов.", true);
    if (!/^\d{5,30}$/.test(a || "")) return answer(cb);
    const ok = kind === "rb";
    const r = await fetch(`${BADGES_BASE}/rebind/${a}${ok ? "/ok" : ""}`, {
      method: ok ? "POST" : "DELETE", headers: { authorization: `Bearer ${WRITE_TOKENS[0]}` },
    });
    const done = r.status === 200, gone = r.status === 404;
    const who = cb.from.username ? "@" + cb.from.username : String(cb.from.id);
    const line = done ? (ok ? `✅ Привязано к новому устройству (${esc(who)})` : `❌ Отказано (${esc(who)})`)
      : gone ? "Запрос уже обработан." : `Ошибка сервера: ${r.status}`;
    console.log(`rebind ${a}: ${ok ? "approve" : "refuse"} by tg ${cb.from.id} → ${r.status}`);
    await tg("editMessageText", { chat_id: cb.message.chat.id, message_id: cb.message.message_id,
      text: `${cb.message.text || ""}\n\n${line}`.slice(0, 4000), parse_mode: "HTML" }).catch(() => {});
    return answer(cb, done ? (ok ? "Привязано" : "Отказано") : gone ? "Уже обработано" : "Ошибка");
  }

  // Owner-only: admin requests and the admins list.
  if (kind === "ap" || kind === "dn" || kind === "rv") {
    if (!isOwner(cb.from)) return answer(cb, "Только для владельца.", true);
    if (!/^\d{3,15}$/.test(a || "")) return answer(cb);
    if (kind === "rv") {
      if (a === OWNER_ID) return answer(cb, "Владельца не отозвать.", true);
      const was = admins[a]; delete admins[a]; save("admins.json", admins);
      if (was) send(a, "Владелец отозвал твою админку SkyTok-бота.").catch(() => {});
      console.log(`admin revoked: tg ${a}`);
      await tg("editMessageText", { chat_id: cb.message.chat.id, message_id: cb.message.message_id, text: adminsListText(),
        parse_mode: "HTML", reply_markup: adminsListMarkup() }).catch(() => {});
      return answer(cb, was ? `Отозвано: @${was.username || a}` : "Уже не админ");
    }
    const req = requests[a];
    delete requests[a]; save("requests.json", requests);
    if (kind === "ap") {
      admins[a] = { username: req?.username || users[a]?.username || "", at: Math.floor(Date.now() / 1000), by: "approved" };
      save("admins.json", admins);
      send(a, "Владелец одобрил: админ-панель открыта. /start — как пользоваться.").catch(() => {});
      console.log(`admin approved: tg ${a}`);
    } else {
      send(a, "Владелец отказал в доступе к админке.").catch(() => {});
      console.log(`admin denied: tg ${a}`);
    }
    await tg("editMessageText", { chat_id: cb.message.chat.id, message_id: cb.message.message_id,
      text: `${kind === "ap" ? "✅ Выдано" : "❌ Отказано"}: @${esc(req?.username || a)} (id <code>${a}</code>)`, parse_mode: "HTML" }).catch(() => {});
    return answer(cb, kind === "ap" ? "Админка выдана" : "Отказано");
  }

  // The public card's «⚙️ Значки»: only the person who called the card, and only while they are an admin.
  if (kind === "m") {
    if (me !== a) return answer(cb, "Эта кнопка только у того, кто вызвал карточку.", true);
    if (!isAdmin(cb.from)) return answer(cb, "Нет доступа к админке SkyTok.", true);
    if (!/^\d{5,25}$/.test(b || "")) return answer(cb);
    const card = cb.inline_message_id ? { inline: cb.inline_message_id } : cb.message ? { chat: cb.message.chat.id, msg: cb.message.message_id } : null;
    // The chat of the card: a chat message's own, or the chat a «via» card was seen in (the bot is a member there).
    const seen = cb.inline_message_id ? viaCards.get(`${me}:${b}`) : null;
    const chat = cb.message?.chat?.id ?? seen?.chat ?? null;
    const replyTo = cb.message?.message_id ?? seen?.msg ?? null;
    // Only one open panel per card.
    const open = Object.entries(sessions).find(([, x]) => x.uid === b && x.summoner === me && JSON.stringify(x.card) === JSON.stringify(card));
    if (open) { await closePanel(open[0]); }
    await openPanel(chat, replyTo, { uid: b, summoner: me, chat, panel: null, card, inlinePanel: !chat });
    return answer(cb, chat ? "Панель — сообщением ниже" : "Карточка стала панелью — «Готово» вернёт её");
  }

  // Panel buttons: the session's summoner only.
  const s = sessions[a];
  if (!s) return answer(cb, "Панель устарела — нажми «⚙️ Значки» ещё раз.", true);
  if (s.summoner !== me || !isAdmin(cb.from)) return answer(cb, "Эта панель не твоя.", true);
  const uid = s.uid;
  try {
    if (kind === "d") { await closePanel(a); return answer(cb, "Готово"); }
    if (kind === "r") {
      cache.delete(uid);
      const e = entryOf(await getDoc("badges"), uid);
      await drawPanel(s, a, e);
      if (!s.inlinePanel) await drawCard(s, e);
      return answer(cb, "Обновлено");
    }
    if (kind === "c") { await startCustom(a, cb.from.id); return answer(cb, "Пустой или настроить сейчас?"); }
    if (kind === "q") {   // back / cancel
      dropPending(a);
      await drawPanel(s, a);
      return answer(cb, "Отменено");
    }
    if (kind === "ce") {
      const st = pendingFor(a);
      dropPending(a);
      if (!st) return answer(cb);
      const { e } = await createCustom(s, a, { title: "Свой значок", desc: "Настрой его в SkyTok: название, описание и картинку." });
      await drawPanel(s, a, e);
      if (!s.inlinePanel) await drawCard(s, e);
      return answer(cb, "Выдан пустой значок — настроит в SkyTok");
    }
    if (kind === "cn") {
      const st = pendingFor(a);
      if (!st) return answer(cb);
      await beginSetup(a, cb.from.id);
      return st.inPanel ? answer(cb, "Отправляй в чат — сообщения сразу удаляются")
                        : tg("answerCallbackQuery", { callback_query_id: cb.id, url: `https://t.me/${botName}` }).catch(() => answer(cb, "Вопросы — в личке с ботом"));
    }
    if (kind === "x") {   // skip the description / the picture
      const st = pendingFor(a);
      if (!st || st.choose || !st.title) return answer(cb);
      if (st.step === "desc") st.desc = "";
      await nextStep(st, null);
      return answer(cb, "Пропущено");
    }
    if (kind === "p" && isCustom(b || "")) {
      const e = entryOf(await getDoc("badges"), uid);
      if (!e.custom[b]) return answer(cb, "Этого значка уже нет.", true);
      await askImage(a, cb.from.id, b, e.custom[b].title || b, s.chat || cb.from.id);
      return s.chat ? answer(cb, "Пришли фото ответом на вопрос бота")
                    : tg("answerCallbackQuery", { callback_query_id: cb.id, url: `https://t.me/${botName}` }).catch(() => answer(cb, "Пришли фото в личку боту"));
    }
    if (kind === "f") {   // 2.1.4: give / take the frame «Лучи» (the owner only)
      if (!isOwner(cb.from)) return answer(cb, "Рамки выдаёт только владелец.", true);
      let on = false;
      const profile = cache.get(uid)?.profile;
      const e = await editEntry(uid, profile, (en) => {
        if (en.frame === "rays") { delete en.frame; delete en.frameAt; delete en.frameBy; }
        else { en.frame = "rays"; en.frameAt = Math.floor(Date.now() / 1000); en.frameBy = "nebeesny"; on = true; }
      });
      console.log(`${on ? "+" : "-"}frame rays -> ${uid} by tg ${me}`);
      await drawPanel(s, a, e);
      if (!s.inlinePanel) await drawCard(s, e);
      return answer(cb, on ? "Рамка «Лучи» выдана" : "Рамка снята");
    }
    if (kind === "rc" || kind === "nr") {   // 2.1.7: recommend (asks the reason) / take it back; 2.1.17: «nr» — not recommended
      const cur = await recOf(uid);
      const wantBad = kind === "nr";
      if (cur && (cur.kind === "bad") === wantBad) {
        await setRec(uid, false);
        console.log(`-rec -> ${uid} by tg ${me}`);
        const e = await withRec(entryOf(await getDoc("badges"), uid), uid);
        const name = cache.get(uid)?.profile?.uniqueId || e.name;
        await announce(s, wantBad ? `${name ? `@${esc(name)}` : `<code>${esc(uid)}</code>`} больше не отмечен как не рекомендуемый`
                                  : `${name ? `@${esc(name)}` : `<code>${esc(uid)}</code>`} больше не рекомендован в SkyTok`);
        await drawPanel(s, a, e);
        if (!s.inlinePanel) await drawCard(s, e);
        return answer(cb, wantBad ? "Отметка снята" : "Рекомендация снята");
      }
      dropPending(a);
      const chat = s.chat || cb.from.id;
      await ask({ token: a, chat, user: cb.from.id, step: wantBad ? "notrec" : "rec" }, cb.from.id,
        wantBad ? "напиши, почему аккаунт не рекомендуется, ответом на это сообщение (до 140 символов). «-» — без причины."
                : "напиши причину рекомендации ответом на это сообщение (до 140 символов). «-» — без причины.");
      return s.chat ? answer(cb, "Напиши причину ответом на вопрос бота")
                    : tg("answerCallbackQuery", { callback_query_id: cb.id, url: `https://t.me/${botName}` }).catch(() => answer(cb, "Причину — в личку боту"));
    }
    if (kind === "g" && b && (OWNER_ONLY.has(b) || isCustom(b)) && !isOwner(cb.from))
      return answer(cb, "Этот значок выдаёт только владелец.", true);
    if (kind === "g" && b && ((TITLES[b] && b !== "owner") || isCustom(b))) {
      let added = false, before = null;
      const profile = cache.get(uid)?.profile;
      const e = await editEntry(uid, profile, (en, doc) => {
        before = { custom: { ...en.custom } };
        if (en.badges.includes(b)) {
          en.badges = en.badges.filter((x) => x !== b);
          delete en.grants[b];
          if (isCustom(b)) delete en.custom[b];
        } else {
          en.badges.push(b);
          en.grants[b] = grantRecord(doc);
          added = true;
        }
      });
      console.log(`${added ? "+" : "-"}${b} -> ${uid} by tg ${me}`);
      const named = added ? e : { ...e, custom: before.custom };   // a removed custom badge is named from before
      await announce(s, grantLine(s, uid, named, b, added, profile));
      await drawPanel(s, a, e);
      if (!s.inlinePanel) await drawCard(s, e);
      return answer(cb, `${added ? "Выдан" : "Снят"}: ${badgeName(b, named)}`);
    }
    return answer(cb);
  } catch (err) {
    console.error("callback:", err.message);
    return answer(cb, "Ошибка: " + err.message.slice(0, 150), true);
  }
}

// 2.1.9: rebind requests from the mod («Попросить перепривязку»), shown once to the owner and every admin.
let rebindSeen = load("rebind-seen.json", {});   // uid -> request time already announced
async function pollRebind() {
  const r = await fetch(`${BADGES_BASE}/rebind.json`, { headers: { authorization: `Bearer ${WRITE_TOKENS[0]}`, "cache-control": "no-store" } });
  if (r.status !== 200) return;
  const all = await r.json().catch(() => ({}));
  let changed = false;
  for (const uid of Object.keys(rebindSeen)) if (!all[uid]) { delete rebindSeen[uid]; changed = true; }
  for (const [uid, q] of Object.entries(all)) {
    if (!/^\d{5,30}$/.test(uid) || rebindSeen[uid] === q.at) continue;
    rebindSeen[uid] = q.at; changed = true;
    const { profile } = await resolve(uid).catch(() => ({}));
    const handle = profile?.uniqueId ? `@${esc(profile.uniqueId)}` : "аккаунт не найден в TikTok";
    const text = `🔁 <b>Перепривязка бейджей</b>\nTikTok: ${handle} (uid <code>${uid}</code>)\n` +
      (q.name ? `Назвался: ${esc(q.name)}\n` : "") +
      "Другое устройство просит право менять цвет ника, рамку и кастом-бейдж этого аккаунта. Старое устройство это право потеряет.\n" +
      "Привязывай, только если уверен, что это сам владелец аккаунта (например, он написал тебе).";
    const markup = { inline_keyboard: [[{ text: "✅ Привязать", callback_data: `rb:${uid}` }, { text: "❌ Отказать", callback_data: `rx:${uid}` }]] };
    for (const id of new Set([OWNER_ID, ...Object.keys(admins)])) await send(id, text, { reply_markup: markup }).catch(() => {});
    console.log(`rebind request ${uid} announced`);
  }
  if (changed) save("rebind-seen.json", rebindSeen);
}

async function main() {
  const me = await tg("getMe");
  botName = me.username;
  botId = me.id;
  await tg("deleteWebhook").catch(() => {});
  // The owner is an admin by id; make sure the list knows them.
  if (!admins[OWNER_ID]) { admins[OWNER_ID] = { username: users[OWNER_ID]?.username || "nebeesny", at: Math.floor(Date.now() / 1000), by: "owner" }; save("admins.json", admins); }
  console.log(`@${botName} up; inline ${me.supports_inline_queries ? "on" : "OFF (enable in @BotFather: /setinline)"}; admins ${Object.keys(admins).length}`);
  setInterval(() => pollRebind().catch((err) => console.error("rebind:", err.message)), 60e3);
  pollRebind().catch((err) => console.error("rebind:", err.message));
  let offset = 0;
  for (;;) {
    let updates = [];
    try {
      updates = await tg("getUpdates", { offset, timeout: 50, allowed_updates: ["message", "callback_query", "inline_query"] });
    } catch (err) {
      console.error("getUpdates:", err.message);
      await sleep(5000);
      continue;
    }
    for (const u of updates) {
      offset = u.update_id + 1;
      if (u.inline_query) { onInline(u.inline_query).catch((err) => console.error("inline:", err.message)); continue; }   // never blocks the rest
      try {
        if (u.message) await onMessage(u.message);
        else if (u.callback_query) await onCallback(u.callback_query);
      } catch (err) {
        console.error("update:", err.message);
        const chatId = u.message?.chat?.id;
        if (chatId && u.message.chat.type === "private" && isAdmin(u.message.from)) send(chatId, "Ошибка: " + esc(err.message.slice(0, 200))).catch(() => {});
      }
    }
    for (const [k, v] of pending) if (Date.now() - v.at > 600e3) pending.delete(k);
  }
}

// BOT_SELFTEST_IMG=<image file>: convert it the way a badge picture is converted, print the result, exit (no upload).
if (process.env.BOT_SELFTEST_IMG) {
  const png = await toBadgePNG(fs.readFileSync(process.env.BOT_SELFTEST_IMG));
  console.log(`png ${png.length} bytes, ${png.readUInt32BE(16)}x${png.readUInt32BE(20)}, signature ${png.subarray(1, 4).toString()}`);
  process.exit(0);
}
// BOT_SELFTEST="<id or @username>": print the card, an announcement and the panel buttons for that query (no Telegram, no writes).
if (process.env.BOT_SELFTEST) {
  const { uid, profile, notFound } = await resolve(process.env.BOT_SELFTEST);
  if (!uid) { console.log("not found:", notFound || process.env.BOT_SELFTEST); process.exit(0); }
  const e = entryOf(await getDoc("badges"), uid);
  const s = { uid, summoner: OWNER_ID };
  console.log(cardText(uid, profile, e).replace(/<[^>]+>/g, ""));
  console.log("announcement:", grantLine(s, uid, e, "supporter", true, profile).replace(/<[^>]+>/g, ""));
  console.log("panel head:", panelText(s, profile, e).split("\n")[0].replace(/<[^>]+>/g, ""));
  console.log("panel buttons:", panelKeyboard("TOKEN", e).inline_keyboard.flat().map((x) => x.text).join(" | "));
  process.exit(0);
}
main().catch((err) => { console.error(err); process.exit(1); });
