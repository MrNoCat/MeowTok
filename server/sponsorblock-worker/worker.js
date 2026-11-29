// MeowTok TikTokBlock / SponsorBlock Backend — Cloudflare Workers + KV
// © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
//
// Endpoints:
//   GET  /api/v1/segments/:videoId  -> { video_id, segments: [...] }
//   POST /api/v1/segments           -> submit/confirm a segment (deduplicates overlapping timestamps & votes)
//   POST /api/v1/vote               -> { video_id, segment_id, delta: 1 | -1 }
//   GET  /api/v1/health             -> { ok: true, service: "meowtok-sponsorblock", version: "1.0" }

const VALID_CATEGORIES = new Set([
  "rubup", "musordrop", "natriavpn", "vpn", "cases", "betting", "generic", "outro"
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

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: JSON_HEADERS });
    }

    const url = new URL(request.url);
    const path = url.pathname;

    if (request.method === "GET" && (path === "/" || path === "/api/v1/health")) {
      return json({
        ok: true,
        service: "meowtok-sponsorblock",
        version: "1.0.0",
        categories: [...VALID_CATEGORIES],
      });
    }

    // GET /api/v1/segments/:videoId
    const segMatch = path.match(/^\/api\/v1\/segments\/([^/]+)$/);
    if (request.method === "GET" && segMatch) {
      const videoId = cleanVideoId(decodeURIComponent(segMatch[1]));
      if (!videoId) return json({ error: "invalid video_id" }, 400);
      const all = await readSegments(env, videoId);
      // Filter out heavily downvoted segments (anti-spam §10.3).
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

      // Basic per-device anti-spam rate limit (max 30 submissions / 10 min).
      const rlKey = "rl:" + deviceId;
      const rlCount = Number((await env.SPONSOR_KV.get(rlKey)) || "0");
      if (rlCount >= 30) {
        return json({ error: "rate limited" }, 429);
      }
      await env.SPONSOR_KV.put(rlKey, String(rlCount + 1), { expirationTtl: 600 });

      const list = await readSegments(env, videoId);
      // Merge/deduplicate matching segment (within 2.5 s start & end tolerance).
      const match = list.find(
        (s) => Math.abs(s.start - start) <= 2.5 && Math.abs(s.end - end) <= 2.5 && s.category === category
      );

      if (match) {
        match.votes = (match.votes || 1) + 1;
        // Weighted average of timestamps for higher precision.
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
