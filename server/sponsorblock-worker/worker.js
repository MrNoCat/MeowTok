// MeowTok TikTokBlock / Self-Learning SponsorBlock Backend — Cloudflare Workers + KV
// © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
//
// Endpoints:
//   GET  /api/v1/health             -> service info
//   GET  /api/v1/segments/:videoId  -> { video_id, segments: [...] }
//   POST /api/v1/segments           -> submit/confirm a video segment (deduplicated + voting)
//   POST /api/v1/vote               -> upvote/downvote a segment
//   GET  /api/v1/learned            -> global self-learned audio fingerprints + ad phrases for ALL MeowTok installs
//   POST /api/v1/learn              -> teach SponsorBlock a new ad audio fingerprint and/or ad phrases

const VALID_CATEGORIES = new Set([
  "rubup", "musordrop", "natriavpn", "vpn", "cases", "betting", "generic", "outro"
]);

const STOP_PHRASES = new Set([
  "привет", "всем привет", "ребята", "короче", "просто", "очень", "спасибо", "пожалуйста",
  "сегодня", "видео", "ролик", "смотри", "давай", "можно", "нужно", "кстати",
  "hello", "hey guys", "thank you", "thanks", "today", "video", "watch"
]);

const JSON_HEADERS = {
  "content-type": "application/json; charset=utf-8",
  "access-control-allow-origin": "*",
  "access-control-allow-methods": "GET, POST, OPTIONS",
  "access-control-allow-headers": "content-type, authorization",
};

const json = (obj, status = 200, extraHeaders = {}) =>
  new Response(JSON.stringify(obj), {
    status,
    headers: { ...JSON_HEADERS, ...extraHeaders },
  });

function cleanVideoId(raw) {
  const s = String(raw || "").trim();
  return /^[0-9A-Za-z_-]{4,64}$/.test(s) ? s : null;
}

async function readSegments(env, videoId) {
  try {
    const raw = await env.SPONSOR_KV.get("vid:" + videoId);
    if (!raw) return [];
    const arr = JSON.parse(raw);
    return Array.isArray(arr) ? arr : [];
  } catch {
    return [];
  }
}

async function writeSegments(env, videoId, list) {
  await env.SPONSOR_KV.put("vid:" + videoId, JSON.stringify(list));
}

async function readLearned(env) {
  try {
    const raw = await env.SPONSOR_KV.get("learned:v1");
    if (!raw) return { version: 1, fingerprints: [], phrases: [] };
    const doc = JSON.parse(raw);
    return {
      version: Number(doc.version) || 1,
      fingerprints: Array.isArray(doc.fingerprints) ? doc.fingerprints : [],
      phrases: Array.isArray(doc.phrases) ? doc.phrases : [],
    };
  } catch {
    return { version: 1, fingerprints: [], phrases: [] };
  }
}

async function writeLearned(env, doc) {
  doc.version = (Number(doc.version) || 1) + 1;
  doc.updated_at = Date.now();
  await env.SPONSOR_KV.put("learned:v1", JSON.stringify(doc));
}

async function checkRateLimit(env, deviceId, bucket, maxPer10Min) {
  const key = `rl:${bucket}:${deviceId}`;
  const cur = Number((await env.SPONSOR_KV.get(key)) || "0");
  if (cur >= maxPer10Min) return false;
  await env.SPONSOR_KV.put(key, String(cur + 1), { expirationTtl: 600 });
  return true;
}

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: JSON_HEADERS });
    }

    const url = new URL(request.url);
    const path = url.pathname;

    if (request.method === "GET" && (path === "/" || path === "/api/v1/health")) {
      const learned = await readLearned(env);
      return json({
        ok: true,
        service: "meowtok-sponsorblock",
        version: "2.0.0",
        categories: [...VALID_CATEGORIES],
        learned_fingerprints: learned.fingerprints.length,
        learned_phrases: learned.phrases.length,
      });
    }

    // GET /api/v1/learned — download global learned audio fingerprints + ad phrases
    if (request.method === "GET" && path === "/api/v1/learned") {
      const doc = await readLearned(env);
      return json(doc, 200, { "cache-control": "public, max-age=60" });
    }

    // POST /api/v1/learn — teach SponsorBlock from user-marked ads (audio fingerprint + phrases)
    if (request.method === "POST" && path === "/api/v1/learn") {
      let body;
      try {
        body = await request.json();
      } catch {
        return json({ error: "invalid json" }, 400);
      }

      const deviceId = String(body.device_id || "anon").slice(0, 64);
      if (!(await checkRateLimit(env, deviceId, "learn", 30))) {
        return json({ error: "rate limited" }, 429);
      }

      const category = VALID_CATEGORIES.has(body.category) ? body.category : "generic";
      const doc = await readLearned(env);
      let learnedFP = false;
      let addedPhrases = 0;

      // 1. Learn audio fingerprint (160..380 uint32 hashes = 640..1520 bytes raw = ~850..2100 chars base64)
      if (typeof body.fp_b64 === "string" && body.fp_b64.length >= 600 && body.fp_b64.length <= 2600) {
        const dur = Math.min(60, Math.max(2.5, Number(body.duration) || 10));
        const fpPrefix = body.fp_b64.slice(0, 64);
        const existing = doc.fingerprints.find((f) => f.fp_b64 && f.fp_b64.slice(0, 64) === fpPrefix);
        if (existing) {
          existing.votes = (existing.votes || 1) + 1;
          existing.dur = Number(((existing.dur + dur) / 2).toFixed(1));
          existing.updated_at = Date.now();
        } else {
          doc.fingerprints.push({
            id: crypto.randomUUID().slice(0, 10),
            category,
            dur: Number(dur.toFixed(1)),
            fp_b64: body.fp_b64,
            votes: 1,
            created_at: Date.now(),
          });
          // Keep up to 64 strongest/newest audio fingerprints.
          if (doc.fingerprints.length > 64) {
            doc.fingerprints.sort((a, b) => (b.votes || 1) - (a.votes || 1) || (b.created_at || 0) - (a.created_at || 0));
            doc.fingerprints = doc.fingerprints.slice(0, 64);
          }
        }
        learnedFP = true;
      }

      // 2. Learn distinctive ad phrases (RU / UK / EN)
      if (Array.isArray(body.phrases)) {
        for (const rawP of body.phrases.slice(0, 10)) {
          const p = String(rawP || "").toLowerCase().replace(/ё/g, "е").replace(/\s+/g, " ").trim();
          if (p.length < 4 || p.length > 48 || STOP_PHRASES.has(p)) continue;
          const ex = doc.phrases.find((x) => x.phrase === p);
          if (ex) {
            ex.votes = (ex.votes || 1) + 1;
            ex.updated_at = Date.now();
          } else {
            doc.phrases.push({
              phrase: p,
              category,
              votes: 1,
              created_at: Date.now(),
            });
          }
          addedPhrases++;
        }
        if (doc.phrases.length > 200) {
          doc.phrases.sort((a, b) => (b.votes || 1) - (a.votes || 1) || (b.created_at || 0) - (a.created_at || 0));
          doc.phrases = doc.phrases.slice(0, 200);
        }
      }

      if (learnedFP || addedPhrases > 0) {
        await writeLearned(env, doc);
      }

      return json({
        ok: true,
        learned_fp: learnedFP,
        learned_phrases: addedPhrases,
        total_fingerprints: doc.fingerprints.length,
        total_phrases: doc.phrases.length,
      });
    }

    // GET /api/v1/segments/:videoId
    const segMatch = path.match(/^\/api\/v1\/segments\/([^/]+)$/);
    if (request.method === "GET" && segMatch) {
      const videoId = cleanVideoId(decodeURIComponent(segMatch[1]));
      if (!videoId) return json({ error: "invalid video_id" }, 400);
      const all = await readSegments(env, videoId);
      const visible = all
        .filter((s) => (typeof s.votes === "number" ? s.votes : 1) >= 0)
        .sort((a, b) => a.start - b.start);
      return json(
        { video_id: videoId, segments: visible },
        200,
        { "cache-control": "public, max-age=30" }
      );
    }

    // POST /api/v1/segments
    if (request.method === "POST" && path === "/api/v1/segments") {
      let body;
      try {
        body = await request.json();
      } catch {
        return json({ error: "invalid json" }, 400);
      }
      const videoId = cleanVideoId(body.video_id);
      if (!videoId) return json({ error: "invalid video_id" }, 400);

      const start = Number(body.start);
      const end = Number(body.end);
      if (!Number.isFinite(start) || !Number.isFinite(end) || start < 0 || end <= start + 0.5 || end - start > 120) {
        return json({ error: "invalid timestamps" }, 400);
      }

      const category = VALID_CATEGORIES.has(body.category) ? body.category : "generic";
      const source = typeof body.source === "string" && body.source.length <= 32 ? body.source : "community";
      const language = ["ru", "uk", "en"].includes(body.language) ? body.language : "ru";
      const confidence = Math.min(1.0, Math.max(0.5, Number(body.confidence) || 0.85));
      const deviceId = String(body.device_id || "anon").slice(0, 64);

      if (!(await checkRateLimit(env, deviceId, "seg", 40))) {
        return json({ error: "rate limited" }, 429);
      }

      const list = await readSegments(env, videoId);
      const match = list.find(
        (s) => Math.abs(s.start - start) <= 2.5 && Math.abs(s.end - end) <= 2.5 && s.category === category
      );

      if (match) {
        match.votes = (match.votes || 1) + 1;
        match.start = Number(((match.start * (match.votes - 1) + start) / match.votes).toFixed(2));
        match.end = Number(((match.end * (match.votes - 1) + end) / match.votes).toFixed(2));
        match.confidence = Number(Math.min(0.99, Math.max(match.confidence || 0.85, confidence) + 0.04).toFixed(2));
        if (match.votes >= 2) match.verified = true;
        match.updated_at = Date.now();
        await writeSegments(env, videoId, list);
        return json({ ok: true, merged: true, segment: match });
      }

      if (list.length >= 20) {
        return json({ error: "too many segments for video" }, 400);
      }

      const seg = {
        id: crypto.randomUUID().slice(0, 12),
        video_id: videoId,
        start: Number(start.toFixed(2)),
        end: Number(end.toFixed(2)),
        category,
        source,
        language,
        confidence: Number(confidence.toFixed(2)),
        votes: 1,
        verified: source === "manual_user" ? true : false,
        created_at: Date.now(),
      };
      list.push(seg);
      await writeSegments(env, videoId, list);
      return json({ ok: true, merged: false, segment: seg }, 201);
    }

    // POST /api/v1/vote
    if (request.method === "POST" && path === "/api/v1/vote") {
      let body;
      try {
        body = await request.json();
      } catch {
        return json({ error: "invalid json" }, 400);
      }
      const videoId = cleanVideoId(body.video_id);
      const segId = String(body.segment_id || "");
      const delta = body.delta === -1 ? -1 : 1;
      if (!videoId || !segId) return json({ error: "invalid parameters" }, 400);

      const list = await readSegments(env, videoId);
      const seg = list.find((s) => s.id === segId);
      if (!seg) return json({ error: "segment not found" }, 404);
      seg.votes = (seg.votes || 1) + delta;
      if (seg.votes >= 2) seg.verified = true;
      if (seg.votes < 0) seg.verified = false;
      await writeSegments(env, videoId, list);
      return json({ ok: true, segment: seg });
    }

    return json({ error: "not found" }, 404);
  },
};
