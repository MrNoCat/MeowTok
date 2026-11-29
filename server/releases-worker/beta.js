// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Beta channel of the Skytok releases server (patcher 1.0.9+). Everything here is behind a token:
//   Authorization: Bearer <token>, X-Skytok-Device: <uuid kept in the patcher's Keychain>
// KV:
//   beta/releases.json, beta/files/<name>   every new build lands here first (prepare-release.sh --publish)
//   tokens/<sha256(token)>                  tester tokens {id, name, created, device, boundAt, lastSeen, revoked}
//   versions/status.json, versions/log.json mod versions the owner switched off (public read: worker.js) + journal
// Secret ADMIN_TOKEN_SHA256: the owner's token (only its hash is stored anywhere).
// Testers may read the beta feed and download from it; a tester token binds to the first device that uses it
// and is refused on any other. The owner may also create / list / revoke tokens and move a beta release into
// the public feed ("promote": files copied to files/, the release put on top of releases.json).

const JSON_TYPE = "application/json; charset=utf-8";

const json = (obj, status = 200) =>
  new Response(JSON.stringify(obj), { status, headers: { "content-type": JSON_TYPE, "cache-control": "no-store" } });

async function sha256(text) {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

// Tokens are compared after removing spaces and upper-casing, so a pasted token works however it was copied.
export const normalize = (t) => (t || "").replace(/\s+/g, "").toUpperCase();

// ---- device keys (2.1.12 security, owner: «uuid устройства можно вытащить через MITM-прокси») ----
// The device id alone is a plain header: whoever saw one request (a MITM proxy on the phone) could replay the token
// with it from anywhere. Sky Patcher 1.2.4+ keeps a P-256 key in the phone's Secure Enclave (it never leaves the
// chip) and signs every beta request: «<nonce>\n<METHOD>\n<path>». The nonce comes from GET /beta/challenge,
// is signed by the server (HMAC), lives 2 minutes and is taken once. The first signed request binds that key to the
// token (on the device it is bound to); from then on a request without that key's signature is refused, so a
// captured request is worth nothing. Tokens without a key keep the device-id check (older patchers go on working).
const NONCE_TTL = 120 * 1000;
const usedNonces = new Map();   // nonce -> expiry: each one is accepted once
const enc = (t) => new TextEncoder().encode(t);
const b64u = (buf) => btoa(String.fromCharCode(...new Uint8Array(buf))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
function unb64(str) {
  let t = String(str).replace(/-/g, "+").replace(/_/g, "/");
  while (t.length % 4) t += "=";
  const bin = atob(t);
  return Uint8Array.from(bin, (ch) => ch.charCodeAt(0));
}
async function nonceKey(env) {
  const secret = env.BETA_NONCE_KEY || env.ADMIN_TOKEN_SHA256 || "";
  return crypto.subtle.importKey("raw", enc("skytok-beta-nonce:" + secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign", "verify"]);
}
async function makeNonce(env) {
  const r = b64u(crypto.getRandomValues(new Uint8Array(18)));
  const t = Date.now().toString(36);
  const mac = b64u(await crypto.subtle.sign("HMAC", await nonceKey(env), enc(r + "." + t)));
  return `${r}.${t}.${mac}`;
}
async function takeNonce(env, nonce) {
  const parts = String(nonce).split(".");
  if (parts.length !== 3 || nonce.length > 200) return false;
  const [r, t, mac] = parts;
  let ok = false;
  try { ok = await crypto.subtle.verify("HMAC", await nonceKey(env), unb64(mac), enc(r + "." + t)); } catch { ok = false; }
  const at = parseInt(t, 36);
  const now = Date.now();
  if (!ok || !Number.isFinite(at) || now - at > NONCE_TTL || at - now > 30 * 1000) return false;
  if (usedNonces.has(nonce)) return false;
  usedNonces.set(nonce, at + NONCE_TTL);
  if (usedNonces.size > 5000) for (const [k, exp] of usedNonces) if (exp < now) usedNonces.delete(k);
  return true;
}
// iOS signs in X9.62 DER; WebCrypto wants r||s (64 bytes).
function derToRaw(der) {
  let i = 2;
  if (der[1] & 0x80) i = 2 + (der[1] & 0x7f);
  const out = new Uint8Array(64);
  for (let n = 0; n < 2; n++) {
    if (der[i] !== 0x02) throw new Error("der");
    const len = der[i + 1];
    let v = der.slice(i + 2, i + 2 + len);
    while (v.length > 32 && v[0] === 0) v = v.slice(1);
    out.set(v, n * 32 + (32 - v.length));
    i += 2 + len;
  }
  return out;
}
async function verifySignature(keyB64, nonce, method, path, sigB64) {
  const raw = unb64(keyB64);
  if (raw.length !== 65 || raw[0] !== 4) return false;   // an uncompressed P-256 public key
  const key = await crypto.subtle.importKey("raw", raw, { name: "ECDSA", namedCurve: "P-256" }, false, ["verify"]);
  let sig = unb64(sigB64);
  if (sig[0] === 0x30) sig = derToRaw(sig);
  return crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, key, sig, enc(`${nonce}\n${method}\n${path}`));
}

// Who is calling: {role: "admin"} | {role: "tester", rec} | {error, status}.
const MAX_ADMIN_KEYS = 3;

async function identify(request, env) {
  // 2.1.43 (owner 27.11: «убери токены беты, теперь она автоматически выдаётся всем, у кого есть саппорт»): on the VPS,
  // server.mjs puts the role of a Sky Patcher session here (it removes any such header a client sent).
  if (env.ACCOUNT_ROLES) {
    const err = request.headers.get("x-skytok-account-error");
    if (err) return { error: err, status: 403 };
    const role = request.headers.get("x-skytok-account-role");
    if (role === "admin") return { role: "admin", account: true };
    if (role === "tester") return { role: "tester", account: true, rec: { name: request.headers.get("x-skytok-account-name") || "tester" } };
  }
  const token = normalize((request.headers.get("authorization") || "").replace(/^Bearer\s+/i, ""));
  const device = (request.headers.get("x-skytok-device") || "").toUpperCase();
  const keyB64 = request.headers.get("x-skytok-key") || "";
  const nonce = request.headers.get("x-skytok-nonce") || "";
  const sigB64 = request.headers.get("x-skytok-sig") || "";
  let signedKey = null;
  if (keyB64 || nonce || sigB64) {
    if (!keyB64 || !nonce || !sigB64 || keyB64.length > 200 || sigB64.length > 200) return { error: "bad_signature", status: 401 };
    if (!(await takeNonce(env, nonce))) return { error: "bad_nonce", status: 401 };
    let ok = false;
    try { ok = await verifySignature(keyB64, nonce, request.method, new URL(request.url).pathname, sigB64); } catch { ok = false; }
    if (!ok) return { error: "bad_signature", status: 401 };
    signedKey = keyB64;
  }
  if (token.length < 16) return { error: "bad_token", status: 401 };
  if (!/^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$/.test(device)) {
    return { error: "bad_device", status: 400 };
  }
  const hash = await sha256(token);
  if (env.ADMIN_TOKEN_SHA256 && hash === env.ADMIN_TOKEN_SHA256.trim().toLowerCase()) {
    // 2.1.19 (owner: «убери дыры… чтобы люди не могли узнать важные токены»): the owner's token was in the public git
    // history and opened everything from any phone. Now it is bound to device keys like a tester's: the first signed
    // requests bind up to MAX_ADMIN_KEYS devices, after that only their signatures open it. Reset on the server only
    // (delete releases/admin/keys.json).
    const keys = (await env.RELEASES.get("admin/keys.json", "json")) || [];
    if (signedKey) {
      if (!keys.includes(signedKey)) {
        if (keys.length >= MAX_ADMIN_KEYS) return { error: "other_device", status: 403 };
        keys.push(signedKey);
        await env.RELEASES.put("admin/keys.json", JSON.stringify(keys));
      }
      return { role: "admin" };
    }
    if (keys.length) return { error: "need_signature", status: 401 };
    return { role: "admin" };
  }
  // Tester tokens are switched off with the account roles: only the owner's own token still opens the channel.
  if (env.ACCOUNT_ROLES) return { error: "tokens_off", status: 403 };
  const key = `tokens/${hash}`;
  const rec = await env.RELEASES.get(key, "json");
  if (!rec) return { error: "bad_token", status: 401 };
  if (rec.revoked) return { error: "revoked", status: 401 };
  const now = new Date().toISOString();
  if (rec.key) {
    // Bound to a device key: only that key's signature opens it (the device id proves nothing any more).
    if (!signedKey) return { error: "need_signature", status: 401 };
    if (signedKey !== rec.key) return { error: "other_device", status: 403 };
  } else if (signedKey) {
    // The first signed request binds the key — on the device the token is already bound to, or a new token.
    if (rec.device && rec.device !== device) return { error: "other_device", status: 403 };
    rec.device = rec.device || device;
    rec.boundAt = rec.boundAt || now;
    rec.key = signedKey;
    rec.keyAt = now;
    rec.lastSeen = now;
    await env.RELEASES.put(key, JSON.stringify(rec));
    return { role: "tester", rec };
  }
  if (rec.key) {
    if (!rec.lastSeen || Date.now() - Date.parse(rec.lastSeen) > 12 * 3600 * 1000) {
      rec.lastSeen = now;
      await env.RELEASES.put(key, JSON.stringify(rec));
    }
  } else if (!rec.device) {
    rec.device = device;
    rec.boundAt = now;
    rec.lastSeen = now;
    await env.RELEASES.put(key, JSON.stringify(rec));
  } else if (rec.device !== device) {
    return { error: "other_device", status: 403 };
  } else if (!rec.lastSeen || Date.now() - Date.parse(rec.lastSeen) > 12 * 3600 * 1000) {
    rec.lastSeen = now;   // at most twice a day: KV writes are limited
    await env.RELEASES.put(key, JSON.stringify(rec));
  }
  return { role: "tester", rec };
}

// 20 characters from an alphabet without look-alikes (no 0/O, 1/I/L), in groups of 4: ~99 bits.
function newToken() {
  const abc = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
  const r = crypto.getRandomValues(new Uint8Array(20));
  const s = [...r].map((b) => abc[b % abc.length]).join("");
  return "SKY-" + s.match(/.{4}/g).join("-");
}

// 2.1.21 (owner: «я могу в бота ввести юзернейм телеграм и выдать бета-тест»): the accounts module (server/vps/accounts.mjs)
// issues a tester token for a Sky Patcher account whose Telegram is linked. Same record as «Создать токен» in the patcher.
export async function issueToken(env, name) {
  const token = newToken();
  const hash = await sha256(normalize(token));
  const rec = { id: hash.slice(0, 12), name: String(name || "").slice(0, 60) || "tester", created: new Date().toISOString(), device: null, revoked: false };
  await env.RELEASES.put(`tokens/${hash}`, JSON.stringify(rec));
  return { id: rec.id, token, hash };
}

export async function tokenAlive(env, hash) {
  const rec = hash ? await env.RELEASES.get(`tokens/${hash}`, "json") : null;
  return !!(rec && !rec.revoked);
}

export async function beta(request, env, url, sub) {
  // A one-time nonce to sign (no token needed: it opens nothing by itself).
  if (sub === "challenge" && (request.method === "GET" || request.method === "POST")) return json({ nonce: await makeNonce(env) });
  // 1.2.5 (owner: «если человеку отзываю токен беты, то скачанная бета у него перестаёт работать»): a beta build carries
  // SkyTokBetaTicket = hex SHA-256 of the tester's token, which is also the token's key here. Public on purpose: the hash
  // opens nothing (every call still needs the token), and the mod asks without one. 200 = alive, 410 = revoked/deleted.
  const tk = sub.match(/^ticket\/([0-9a-f]{64})$/);
  if (tk && (request.method === "GET" || request.method === "HEAD")) {
    const rec = await env.RELEASES.get(`tokens/${tk[1]}`, "json");
    const owner = env.ADMIN_TOKEN_SHA256 && tk[1] === env.ADMIN_TOKEN_SHA256.trim().toLowerCase();
    // 2.1.43: with tokens off, a beta build made with a tester token stops working (it gets 410 «revoked»).
    const alive = owner || (!env.ACCOUNT_ROLES && rec && !rec.revoked);
    return json(alive ? { ok: true } : { revoked: true }, alive ? 200 : 410);
  }
  const who = await identify(request, env);
  if (who.error) return json({ error: who.error }, who.status);
  const admin = who.role === "admin";
  const method = request.method;
  const read = method === "GET" || method === "HEAD";

  if (sub === "auth" && method === "POST") {
    return json({ role: who.role, name: admin ? "owner" : who.rec.name });
  }
  if (sub === "releases.json" && read) {
    const body = (await env.RELEASES.get("beta/releases.json")) || "[]";
    return new Response(method === "HEAD" ? null : body, { headers: { "content-type": JSON_TYPE, "cache-control": "no-store" } });
  }
  const f = sub.match(/^files\/([A-Za-z0-9._-]+\.(zip|ipa))$/);
  if (f && read) {
    const body = await env.RELEASES.get(`beta/files/${f[1]}`, "arrayBuffer");
    if (body === null) return json({ error: "not_found" }, 404);
    return new Response(method === "HEAD" ? null : body, {
      headers: { "content-type": f[2] === "zip" ? "application/zip" : "application/octet-stream",
                 "cache-control": "no-store", "content-disposition": `attachment; filename="${f[1]}"` },
    });
  }
  if (!sub.startsWith("admin/")) return json({ error: "not_found" }, 404);
  if (!admin) return json({ error: "forbidden" }, 403);

  if (sub === "admin/tokens" && method === "GET") {
    const tokens = [];
    let cursor;
    do {
      const page = await env.RELEASES.list({ prefix: "tokens/", cursor });
      for (const k of page.keys) {
        const rec = await env.RELEASES.get(k.name, "json");
        if (rec) {
          tokens.push({ id: rec.id, name: rec.name, created: rec.created, bound: !!rec.device, keyBound: !!rec.key,
                        boundAt: rec.boundAt || null, lastSeen: rec.lastSeen || null, revoked: !!rec.revoked });
        }
      }
      cursor = page.list_complete ? undefined : page.cursor;
    } while (cursor);
    tokens.sort((a, b) => (b.created || "").localeCompare(a.created || ""));
    return json({ tokens });
  }
  if (sub === "admin/tokens" && method === "POST" && env.ACCOUNT_ROLES) return json({ error: "tokens_off" }, 410);
  if (sub === "admin/tokens" && method === "POST") {
    const body = await request.json().catch(() => ({}));
    const name = String(body.name || "").trim().slice(0, 60);
    if (!name) return json({ error: "name_required" }, 400);
    const token = newToken();
    const hash = await sha256(normalize(token));
    const rec = { id: hash.slice(0, 12), name, created: new Date().toISOString(), device: null, revoked: false };
    await env.RELEASES.put(`tokens/${hash}`, JSON.stringify(rec));
    // The token itself is returned once, here; only its hash is stored.
    return json({ id: rec.id, name, token });
  }
  if (sub === "admin/revoke" && method === "POST") {
    const body = await request.json().catch(() => ({}));
    const id = String(body.id || "");
    if (!/^[0-9a-f]{12}$/.test(id)) return json({ error: "bad_id" }, 400);
    const page = await env.RELEASES.list({ prefix: `tokens/${id}` });
    if (!page.keys.length) return json({ error: "not_found" }, 404);
    const rec = await env.RELEASES.get(page.keys[0].name, "json");
    rec.revoked = true;
    rec.revokedAt = new Date().toISOString();
    await env.RELEASES.put(page.keys[0].name, JSON.stringify(rec));
    return json({ ok: true, id });
  }
  if (sub === "admin/promote" && method === "POST") {
    const body = await request.json().catch(() => ({}));
    return promote(env, url.origin, String(body.tag || ""), body);
  }
  // 1.2.5 (owner: «добавь возможность откладывать обновления, по таймеру, на дату»): the same promote, run by the
  // server at `at` (runSchedule, every 30 s from server/vps/server.mjs). One pending entry per beta tag.
  if (sub === "admin/schedule" && read) {
    return json({ schedule: await readSchedule(env), log: ((await env.RELEASES.get("beta/schedule-log.json", "json")) || []).slice(0, 30) });
  }
  if (sub === "admin/schedule" && method === "POST") {
    const body = await request.json().catch(() => ({}));
    const tag = String(body.tag || "");
    const at = Date.parse(String(body.at || ""));
    const betaFeed = (await env.RELEASES.get("beta/releases.json", "json")) || [];
    if (!betaFeed.some((r) => r.tag_name === tag)) return json({ error: "not_found" }, 404);
    if (!Number.isFinite(at) || at < Date.now() - 60000 || at > Date.now() + 366 * 86400000) return json({ error: "bad_time" }, 400);
    const edit = { version: body.version, name: body.name, notes: body.notes };
    if (edit.version && !VERSION_RE.test(String(edit.version).trim())) return json({ error: "bad_version" }, 400);
    const list = (await readSchedule(env)).filter((e) => e.tag !== tag);
    const entry = { id: crypto.randomUUID(), tag, at: new Date(at).toISOString().replace(/\.\d+Z$/, "Z"), edit,
                    created: new Date().toISOString().replace(/\.\d+Z$/, "Z"), origin: url.origin };
    list.push(entry);
    list.sort((a, b) => a.at.localeCompare(b.at));
    await env.RELEASES.put("beta/schedule.json", JSON.stringify(list, null, 1));
    return json({ ok: true, entry });
  }
  if (sub === "admin/schedule/cancel" && method === "POST") {
    const body = await request.json().catch(() => ({}));
    const list = await readSchedule(env);
    const left = list.filter((e) => e.id !== String(body.id || ""));
    if (left.length === list.length) return json({ error: "not_found" }, 404);
    await env.RELEASES.put("beta/schedule.json", JSON.stringify(left, null, 1));
    return json({ ok: true });
  }
  // 1.2.0: switch a mod version off / on for everyone (the mod reads /versions/status.json), with a journal.
  if (sub === "admin/version-status" && method === "POST") {
    const body = await request.json().catch(() => ({}));
    const version = String(body.version || "").trim();
    if (!VERSION_RE.test(version) || typeof body.revoked !== "boolean") return json({ error: "bad_version" }, 400);
    const status = await readStatus(env);
    const now = new Date().toISOString().replace(/\.\d+Z$/, "Z");
    const was = !!status.revoked[version];
    if (body.revoked) status.revoked[version] = { at: now, by: "owner" };
    else delete status.revoked[version];
    status.updated = now;
    await env.RELEASES.put("versions/status.json", JSON.stringify(status, null, 1));
    if (was !== body.revoked) {
      const log = (await env.RELEASES.get("versions/log.json", "json")) || [];
      log.unshift({ at: now, by: "owner (@nebeesny)", version, action: body.revoked ? "revoke" : "activate" });
      await env.RELEASES.put("versions/log.json", JSON.stringify(log.slice(0, 500), null, 1));
    }
    return json({ ok: true, status });
  }
  if (sub === "admin/version-status/log" && read) {
    return json({ log: (await env.RELEASES.get("versions/log.json", "json")) || [] });
  }
  return json({ error: "not_found" }, 404);
}

const VERSION_RE = /^\d{1,4}(\.\d{1,4}){0,3}$/;

async function readSchedule(env) {
  const s = await env.RELEASES.get("beta/schedule.json", "json");
  return Array.isArray(s) ? s : [];
}

// Runs every due entry once (server.mjs calls this every 30 s). A failed promote is logged and dropped, not retried
// forever; the owner sees it in the patcher (schedule log) and can schedule again.
let scheduleBusy = false;
export async function runSchedule(env, origin) {
  if (scheduleBusy) return;
  scheduleBusy = true;
  try {
    const list = await readSchedule(env);
    const now = Date.now();
    const due = list.filter((e) => Date.parse(e.at) <= now);
    if (!due.length) return;
    await env.RELEASES.put("beta/schedule.json", JSON.stringify(list.filter((e) => !due.includes(e)), null, 1));
    const log = (await env.RELEASES.get("beta/schedule-log.json", "json")) || [];
    for (const e of due) {
      const res = await promote(env, e.origin || origin, e.tag, e.edit || {});
      const out = await res.json().catch(() => ({}));
      log.unshift({ at: new Date().toISOString().replace(/\.\d+Z$/, "Z"), planned: e.at, tag: e.tag,
                    ok: !!out.ok, result: out.ok ? out.tag : out.error || String(res.status) });
    }
    await env.RELEASES.put("beta/schedule-log.json", JSON.stringify(log.slice(0, 100), null, 1));
  } catch (err) {
    console.error("schedule:", err);
  } finally {
    scheduleBusy = false;
  }
}
const LANGS = ["en", "uk", "be"];

export async function readStatus(env) {
  const s = (await env.RELEASES.get("versions/status.json", "json")) || {};
  return { revoked: s.revoked && typeof s.revoked === "object" ? s.revoked : {}, updated: s.updated || null };
}

// Owner 2026-11-22: «чендж логи переводи всегда на все языки патчера, и показывается именно твой язык всегда».
// Every public changelog gets en/uk/be. A translation the patcher sent is used when it has as many lines as the
// Russian text; otherwise each line comes from the translation memory i18n/notes.json ({"<ru line>": {en,uk,be}},
// uploaded from patcher/release/notes-i18n.json). A line the memory doesn't know stays Russian for now and is
// listed in i18n/missing.json, so it gets translated (apply-i18n.py) right after.
async function translate(env, ru, sent = {}) {
  const ruLines = ru.split("\n").map((l) => l.trim()).filter(Boolean);
  const mem = (await env.RELEASES.get("i18n/notes.json", "json")) || {};
  const out = {};
  const missing = new Set();
  for (const l of LANGS) {
    const given = String(sent[l] || "").split("\n").map((x) => x.trim()).filter(Boolean);
    if (given.length === ruLines.length) { out[l] = given.join("\n").slice(0, 8000); continue; }
    out[l] = ruLines.map((x) => {
      const t = mem[x] && mem[x][l];
      if (!t) missing.add(x);
      return t || x;
    }).join("\n").slice(0, 8000);
  }
  if (missing.size) {
    const prev = (await env.RELEASES.get("i18n/missing.json", "json")) || [];
    await env.RELEASES.put("i18n/missing.json", JSON.stringify([...new Set([...prev, ...missing])], null, 1));
  }
  return out;
}

// The machine lines of a release body (sha256 …, patcher: …, tiktok: …) stay; the human changelog is replaced.
function withNotes(body, notes) {
  const machine = String(body || "").split("\n").filter((l) => {
    const t = l.replace(/`/g, "").trim().toLowerCase();
    return t.startsWith("sha256 ") || t.startsWith("patcher:") || t.startsWith("tiktok:");
  });
  return [String(notes).trim(), "", ...machine].join("\n").trim() + "\n";
}

// Beta release -> public feed, with its notes: files copied from beta/files/ to files/, the release put on top
// of releases.json (published now, so the mod's own update check sees it as the newest). Older public
// releases pointing at a file of the same name (the patcher IPA) get its new digest, as set-notes.py does.
// 1.2.0 (owner: «перед публикацией беты в открытый патчер можно изменить версию и название»; «выбрать, с каких версий
// начинается чендж лог»): optional edit {version, name, notes: {ru, en, uk, be}}. A new version becomes the public
// tag v<version> and display_version (the patcher writes it into the IPA's Info.plist as SkyTokDisplayVersion, the mod
// shows it and is deactivated by it); name → update_name («Epic Style Update», Info.plist SkyTokUpdateName) and the
// title «SkyTok <version> · <name>»; mod_version keeps what the dylib itself was built as.
async function promote(env, origin, tag, edit = {}) {
  const betaFeed = (await env.RELEASES.get("beta/releases.json", "json")) || [];
  const rel = betaFeed.find((r) => r.tag_name === tag);
  if (!rel) return json({ error: "not_found" }, 404);
  const pub = (await env.RELEASES.get("releases.json", "json")) || [];
  const builtAs = String(rel.mod_version || tag.replace(/^v/, "").split("-")[0]);
  let version = edit.version === undefined || edit.version === null ? "" : String(edit.version).trim();
  if (version && !VERSION_RE.test(version)) return json({ error: "bad_version" }, 400);
  const name = String(edit.name || "").trim().slice(0, 60);
  const notes = edit.notes && typeof edit.notes === "object" ? edit.notes : null;
  // Already public (pressed twice, or promoted from the app and then --promote): nothing to do.
  const already = pub.some((r) => r.tag_name === tag || (rel.promoted_as && r.tag_name === rel.promoted_as));
  const pubTag = already ? (rel.promoted_as || tag) : version ? `v${version}` : tag;
  if (!already && pubTag !== tag && pub.some((r) => r.tag_name === pubTag)) return json({ error: "tag_exists" }, 409);
  if (!already) {
    const out = JSON.parse(JSON.stringify(rel));
    delete out.promoted;
    delete out.promoted_at;
    delete out.promoted_as;
    out.tag_name = pubTag;
    out.mod_version = builtAs;
    out.prerelease = false;   // public now (prepare-release.sh --promote did this; the app's promote did not)
    if (version || name) {
      const v = version || builtAs;
      out.display_version = v;
      if (name) out.update_name = name;
      out.name = name ? `SkyTok ${v} · ${name}` : `SkyTok ${v}`;
    }
    if (notes && String(notes.ru || "").trim()) {
      out.body = withNotes(out.body, String(notes.ru).slice(0, 8000));
      out.notes_i18n = await translate(env, String(notes.ru), notes);
    } else if (rel.notes_i18n) {
      out.notes_i18n = rel.notes_i18n;
    }
    for (const a of out.assets) {
      const m = (a.browser_download_url || "").match(/\/beta\/files\/([A-Za-z0-9._-]+)$/);
      if (!m) continue;
      const data = await env.RELEASES.get(`beta/files/${m[1]}`, "arrayBuffer");
      if (data === null) return json({ error: "missing_file", file: m[1] }, 500);
      await env.RELEASES.put(`files/${m[1]}`, data);
      a.browser_download_url = `${origin}/files/${m[1]}`;
    }
    out.published_at = new Date().toISOString().replace(/\.\d+Z$/, "Z");
    for (const r of pub) {
      for (const a of r.assets || []) {
        const same = out.assets.find((x) => x.name === a.name && x.browser_download_url.includes("/files/"));
        if (same && a.digest !== same.digest) {
          a.digest = same.digest;
          a.size = same.size;
        }
      }
    }
    pub.unshift(out);
    await env.RELEASES.put("releases.json", JSON.stringify(pub, null, 1));
  }
  rel.promoted = true;
  rel.promoted_at = new Date().toISOString().replace(/\.\d+Z$/, "Z");
  if (pubTag !== tag) rel.promoted_as = pubTag;
  await env.RELEASES.put("beta/releases.json", JSON.stringify(betaFeed, null, 1));
  return json({ ok: true, tag: pubTag });
}
