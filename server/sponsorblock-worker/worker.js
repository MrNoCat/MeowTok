// MeowTok SponsorBlock Backend v3.0 — Real YouTube SponsorBlock Architecture on Cloudflare Workers + KV
// © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
//
// Implements official YouTube SponsorBlock protocol + TikTok categories:
//   GET  /api/skipSegments/:hashPrefix   -> Privacy-preserving 4-char SHA-256 prefix lookup (k-anonymity!)
//                                           with weighted-vote overlap clustering (chooseBestSegments)
//   POST /api/skipSegments               -> Submit segment(s) with full-video anti-spam guardrails & reputation
//   POST /api/voteOnSponsorTime          -> Upvote (type=1) / Downvote (type=0) with per-user dedup & reputation
//   POST /api/viewedVideoSponsorTime     -> Increment segment skip counter
//   GET  /api/v1/health                  -> Service status & stats
//   GET  /api/v1/segments/:videoId       -> Legacy direct video lookup (backwards compatible)
//   POST /api/v1/segments                -> Legacy direct submit (writes to both vid: and pfx: hash index)
//   POST /api/v1/vote                    -> Legacy vote endpoint
//   GET  /api/v1/learned                 -> Entropy-verified learned phrases / audio fingerprints
//   POST /api/v1/learn                   -> Strict anti-silence validated learning endpoint

const VALID_CATEGORIES = new Set([
  "sponsor", "selfpromo", "interaction", "intro", "outro", "filler",
  "rubup", "musordrop", "natriavpn", "vpn", "cases", "betting", "generic"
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

async function sha256Hex(str) {
  const data = new TextEncoder().encode(str);
  const hashBuf = await crypto.subtle.digest("SHA-256", data);
  return [...new Uint8Array(hashBuf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

// Strict entropy validator for audio fingerprints:
// Rejects all-zero silence (AAAA...), trailing silence, and low-entropy noise!
function isValidAudioFingerprint(b64, dur) {
  if (typeof b64 !== "string" || b64.length < 600 || b64.length > 2600) return false;
  if (!Number.isFinite(dur) || dur < 3.0 || dur > 45.0) return false;
  let bytes;
  try {
    const bin = atob(b64);
    bytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  } catch {
    return false;
  }
  const wordCount = Math.floor(bytes.length / 4);
  if (wordCount < 160 || wordCount > 600) return false;
  const view = new DataView(bytes.buffer);
  let nonZero = 0;
  let totalOnes = 0;
  let transitions = 0;
  let prev = 0;
  for (let i = 0; i < wordCount; i++) {
    const w = view.getUint32(i * 4, true);
    if (w !== 0 && w !== 0xffffffff) nonZero++;
    if (i > 0 && w !== prev) transitions++;
    prev = w;
    // Brian Kernighan popcount
    let x = w >>> 0;
    while (x) { x &= x - 1; totalOnes++; }
  }
  const nonZeroRatio = nonZero / wordCount;
  const bitDensity = totalOnes / (wordCount * 32);
  const transitionRatio = transitions / Math.max(1, wordCount - 1);
  return nonZeroRatio >= 0.90 && bitDensity >= 0.32 && bitDensity <= 0.68 && transitionRatio >= 0.70;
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
  const hash = await sha256Hex(videoId);
  const prefix = hash.slice(0, 4);
  await env.SPONSOR_KV.put("vid:" + videoId, JSON.stringify(list));

  // Maintain YouTube SponsorBlock 4-char SHA-256 hash-prefix bucket!
  let bucket = {};
  try {
    const raw = await env.SPONSOR_KV.get("pfx:" + prefix);
    if (raw) bucket = JSON.parse(raw) || {};
  } catch {
    bucket = {};
  }
  const visible = list.filter((s) => (typeof s.votes === "number" ? s.votes : 1) > -2 && !s.shadowHidden);
  if (visible.length > 0) {
    bucket[videoId] = { hash, segments: visible };
  } else {
    delete bucket[videoId];
  }
  await env.SPONSOR_KV.put("pfx:" + prefix, JSON.stringify(bucket));
}

async function readPrefixBucket(env, prefix) {
  try {
    const raw = await env.SPONSOR_KV.get("pfx:" + prefix);
    if (!raw) return {};
    return JSON.parse(raw) || {};
  } catch {
    return {};
  }
}

async function getUserRep(env, userHash) {
  try {
    const v = await env.SPONSOR_KV.get("rep:" + userHash);
    return v !== null ? Number(v) : 0;
  } catch {
    return 0;
  }
}

async function adjustUserRep(env, userHash, delta) {
  if (!userHash) return;
  const cur = await getUserRep(env, userHash);
  const next = Math.max(-50, Math.min(200, cur + delta));
  await env.SPONSOR_KV.put("rep:" + userHash, String(next));
}

// YouTube SponsorBlock weighted-vote overlap clustering algorithm:
// Groups overlapping segments of the same category and picks the highest-weighted representative.
function chooseBestSegments(rawSegments) {
  const valid = rawSegments.filter((s) => {
    const votes = typeof s.votes === "number" ? s.votes : 1;
    if (s.shadowHidden) return false;
    if (votes <= -2) return false;
    if (votes < 0 && !s.verified && !s.locked) return false;
    if (!Number.isFinite(s.start) || !Number.isFinite(s.end) || s.end <= s.start + 0.5) return false;
    if (s.videoDuration > 0 && (s.end - s.start) / s.videoDuration >= 0.85 && s.actionType !== "full") return false;
    return true;
  });

  // Group overlapping segments by category
  const sorted = [...valid].sort((a, b) => a.start - b.start);
  const clusters = [];
  for (const seg of sorted) {
    let placed = false;
    for (const cl of clusters) {
      if (cl.category === seg.category && seg.start <= cl.maxEnd + 1.0 && seg.end >= cl.minStart - 1.0) {
        cl.items.push(seg);
        cl.minStart = Math.min(cl.minStart, seg.start);
        cl.maxEnd = Math.max(cl.maxEnd, seg.end);
        placed = true;
        break;
      }
    }
    if (!placed) {
      clusters.push({ category: seg.category, minStart: seg.start, maxEnd: seg.end, items: [seg] });
    }
  }

  // Pick highest-score segment in each cluster (locked > verified > highest votes + views)
  const chosen = [];
  for (const cl of clusters) {
    cl.items.sort((a, b) => {
      if (Boolean(b.locked) !== Boolean(a.locked)) return b.locked ? 1 : -1;
      const scoreB = (b.votes || 0) * 10 + (b.verified ? 5 : 0) + Math.min(5, (b.views || 0) * 0.1);
      const scoreA = (a.votes || 0) * 10 + (a.verified ? 5 : 0) + Math.min(5, (a.views || 0) * 0.1);
      return scoreB - scoreA;
    });
    chosen.push(cl.items[0]);
  }
  return chosen.sort((a, b) => a.start - b.start);
}

function formatYTSBSegment(s) {
  return {
    UUID: s.id,
    id: s.id,
    segment: [Number(s.start.toFixed(2)), Number(s.end.toFixed(2))],
    start: Number(s.start.toFixed(2)),
    end: Number(s.end.toFixed(2)),
    category: s.category || "sponsor",
    actionType: s.actionType || "skip",
    votes: typeof s.votes === "number" ? s.votes : 1,
    locked: Boolean(s.locked),
    verified: Boolean(s.verified),
    confidence: Number(s.confidence || 0.95),
    videoDuration: Number(s.videoDuration || 0),
    views: Number(s.views || 0),
    language: s.language || "ru",
    source: s.source || "manual_user",
  };
}

async function readLearned(env) {
  try {
    const raw = await env.SPONSOR_KV.get("learned:v1");
    if (!raw) return { version: 1, fingerprints: [], phrases: [] };
    const doc = JSON.parse(raw);
    // Always filter out any corrupted/silent fingerprints!
    const cleanFPs = (Array.isArray(doc.fingerprints) ? doc.fingerprints : []).filter((f) =>
      isValidAudioFingerprint(f.fp_b64, Number(f.dur))
    );
    const cleanPhrases = (Array.isArray(doc.phrases) ? doc.phrases : []).filter(
      (p) => typeof p.phrase === "string" && p.phrase.length >= 5 && !STOP_PHRASES.has(p.phrase)
    );
    return {
      version: Number(doc.version) || 1,
      fingerprints: cleanFPs,
      phrases: cleanPhrases,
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

async function submitSingleSegment(env, params) {
  const { videoId, start, end, category, actionType, source, language, confidence, userHash, videoDuration } = params;
  if (!Number.isFinite(start) || !Number.isFinite(end) || start < 0 || end <= start + 0.5 || end - start > 180) {
    return { error: "invalid timestamps", status: 400 };
  }
  // Real YouTube SponsorBlock guardrail: reject segments covering >= 85% of the video!
  if (videoDuration > 0 && (end - start) / videoDuration >= 0.85 && actionType !== "full") {
    return { error: "segment covers full video (rejected to prevent false full-video skips)", status: 400 };
  }
  const rep = await getUserRep(env, userHash);
  const shadowHidden = rep <= -5;

  const list = await readSegments(env, videoId);
  const match = list.find(
    (s) => !s.shadowHidden && Math.abs(s.start - start) <= 2.5 && Math.abs(s.end - end) <= 2.5 && s.category === category
  );

  if (match) {
    match.votes = (match.votes || 1) + 1;
    match.start = Number(((match.start * (match.votes - 1) + start) / match.votes).toFixed(2));
    match.end = Number(((match.end * (match.votes - 1) + end) / match.votes).toFixed(2));
    match.confidence = Number(Math.min(0.99, Math.max(match.confidence || 0.90, confidence) + 0.03).toFixed(2));
    if (videoDuration > 0 && !match.videoDuration) match.videoDuration = Number(videoDuration.toFixed(2));
    if (match.votes >= 2) match.verified = true;
    match.updated_at = Date.now();
    await writeSegments(env, videoId, list);
    return { ok: true, merged: true, segment: formatYTSBSegment(match), status: 200 };
  }

  if (list.length >= 25) {
    return { error: "too many segments for video", status: 400 };
  }

  const seg = {
    id: crypto.randomUUID().replace(/-/g, "").slice(0, 16),
    video_id: videoId,
    start: Number(start.toFixed(2)),
    end: Number(end.toFixed(2)),
    category,
    actionType: actionType || "skip",
    source,
    language,
    confidence: Number(confidence.toFixed(2)),
    videoDuration: videoDuration > 0 ? Number(videoDuration.toFixed(2)) : 0,
    votes: rep >= 3 ? 2 : 1,
    views: 0,
    verified: source === "manual_user" || rep >= 3,
    locked: false,
    shadowHidden,
    submitter: userHash,
    created_at: Date.now(),
  };
  list.push(seg);
  await writeSegments(env, videoId, list);
  return { ok: true, merged: false, segment: formatYTSBSegment(seg), status: 201 };
}

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: JSON_HEADERS });
    }

    const url = new URL(request.url);
    const path = url.pathname;

    // 0. MeowPatcher HTTPS itms-services install manifest -> points iOS installd to 127.0.0.1:47555/meowtok.ipa
    if ((request.method === "GET" || request.method === "HEAD") && path === "/install/manifest.plist") {
      const bundle = url.searchParams.get("bundle") || "com.zhiliaoapp.musically";
      if (!/^[A-Za-z0-9][A-Za-z0-9.-]{0,154}$/.test(bundle)) {
        return new Response("bad bundle id", { status: 400 });
      }
      const xml = (s) => s.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
      const title = xml((url.searchParams.get("title") || "MeowTok").slice(0, 64));
      const version = xml((url.searchParams.get("version") || "47.9.0").slice(0, 32));
      const plist = `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>items</key><array><dict>
<key>assets</key><array><dict><key>kind</key><string>software-package</string>
<key>url</key><string>http://127.0.0.1:47555/meowtok.ipa</string></dict></array>
<key>metadata</key><dict><key>bundle-identifier</key><string>${bundle}</string>
<key>bundle-version</key><string>${version}</string><key>kind</key><string>software</string>
<key>title</key><string>${title}</string></dict>
</dict></array></dict></plist>
`;
      return new Response(request.method === "HEAD" ? null : plist, {
        status: 200,
        headers: {
          "content-type": "text/xml; charset=utf-8",
          "cache-control": "no-store",
          "access-control-allow-origin": "*",
        },
      });
    }

    // 1. Health & service info
    if (request.method === "GET" && (path === "/" || path === "/api/v1/health")) {
      const learned = await readLearned(env);
      return json({
        ok: true,
        service: "meowtok-sponsorblock",
        version: "3.0.0",
        protocol: "youtube-sponsorblock-hash-prefix",
        categories: [...VALID_CATEGORIES],
        learned_fingerprints: learned.fingerprints.length,
        learned_phrases: learned.phrases.length,
      });
    }

    // 2. REAL YOUTUBE SPONSORBLOCK ENDPOINT: GET /api/skipSegments/:hashPrefix (k-anonymity 4-char SHA-256 prefix!)
    const pfxMatch = path.match(/^\/api\/skipSegments\/([0-9a-fA-F]{4,8})$/);
    if (request.method === "GET" && pfxMatch) {
      const fullPrefix = pfxMatch[1].toLowerCase();
      const bucketKey = fullPrefix.slice(0, 4);
      const bucket = await readPrefixBucket(env, bucketKey);
      const out = [];
      for (const [vid, entry] of Object.entries(bucket)) {
        if (!entry || !Array.isArray(entry.segments)) continue;
        if (entry.hash && !entry.hash.startsWith(fullPrefix)) continue;
        const best = chooseBestSegments(entry.segments);
        if (best.length > 0) {
          out.push({
            videoID: vid,
            hash: entry.hash || (await sha256Hex(vid)),
            segments: best.map(formatYTSBSegment),
          });
        }
      }
      if (!out.length) return json([], 404, { "cache-control": "public, max-age=15" });
      return json(out, 200, { "cache-control": "public, max-age=30" });
    }

    // 3. REAL YOUTUBE SPONSORBLOCK ENDPOINT: POST /api/skipSegments
    if (request.method === "POST" && path === "/api/skipSegments") {
      let body;
      try { body = await request.json(); } catch { return json({ error: "invalid json" }, 400); }
      const videoId = cleanVideoId(body.videoID || body.video_id);
      if (!videoId) return json({ error: "invalid videoID" }, 400);

      const rawUser = String(body.userID || body.device_id || "anon").slice(0, 64);
      const userHash = (await sha256Hex(rawUser)).slice(0, 16);
      if (!(await checkRateLimit(env, userHash, "seg", 40))) {
        return json({ error: "rate limited" }, 429);
      }

      const videoDuration = Math.max(0, Number(body.videoDuration || body.video_duration || 0));
      const segInputs = Array.isArray(body.segments)
        ? body.segments
        : [{ segment: [body.start, body.end], category: body.category, actionType: body.actionType }];

      const created = [];
      for (const item of segInputs.slice(0, 5)) {
        const pair = Array.isArray(item.segment) ? item.segment : [item.start, item.end];
        const category = VALID_CATEGORIES.has(item.category) ? item.category : "sponsor";
        const res = await submitSingleSegment(env, {
          videoId,
          start: Number(pair[0]),
          end: Number(pair[1]),
          category,
          actionType: item.actionType === "mute" || item.actionType === "full" ? item.actionType : "skip",
          source: typeof body.source === "string" ? body.source.slice(0, 32) : "manual_user",
          language: ["ru", "uk", "en"].includes(body.language) ? body.language : "ru",
          confidence: Math.min(1.0, Math.max(0.5, Number(body.confidence) || 0.96)),
          userHash,
          videoDuration,
        });
        if (res.error) return json({ error: res.error }, res.status);
        created.push(res.segment);
      }
      return json({ ok: true, segments: created }, 201);
    }

    // 4. REAL YOUTUBE SPONSORBLOCK ENDPOINT: POST /api/voteOnSponsorTime (type: 0=downvote, 1=upvote)
    if (request.method === "POST" && (path === "/api/voteOnSponsorTime" || path === "/api/v1/vote")) {
      let body;
      try { body = await request.json(); } catch { return json({ error: "invalid json" }, 400); }
      const videoId = cleanVideoId(body.videoID || body.video_id);
      const segId = String(body.UUID || body.segment_id || "");
      const rawUser = String(body.userID || body.device_id || "anon").slice(0, 64);
      const userHash = (await sha256Hex(rawUser)).slice(0, 16);
      let delta = 0;
      if (path === "/api/voteOnSponsorTime") {
        delta = Number(body.type) === 0 ? -1 : Number(body.type) === 1 ? 1 : 0;
      } else {
        delta = body.delta === -1 ? -1 : 1;
      }
      if (!videoId || !segId || delta === 0) return json({ error: "invalid parameters" }, 400);

      // Per-user vote deduplication
      const voteKey = `vote:${userHash}:${segId}`;
      const prevVote = Number((await env.SPONSOR_KV.get(voteKey)) || "0");
      if (prevVote === delta) {
        return json({ ok: true, duplicate: true });
      }
      await env.SPONSOR_KV.put(voteKey, String(delta), { expirationTtl: 86400 * 30 });

      const list = await readSegments(env, videoId);
      const seg = list.find((s) => s.id === segId);
      if (!seg) return json({ error: "segment not found" }, 404);

      const effectiveDelta = delta - prevVote;
      seg.votes = (typeof seg.votes === "number" ? seg.votes : 1) + effectiveDelta;
      if (seg.votes >= 2) seg.verified = true;
      if (seg.votes <= -1) seg.verified = false;
      if (seg.submitter && seg.submitter !== userHash) {
        await adjustUserRep(env, seg.submitter, effectiveDelta);
      }
      await writeSegments(env, videoId, list);
      return json({ ok: true, segment: formatYTSBSegment(seg) });
    }

    // 5. REAL YOUTUBE SPONSORBLOCK ENDPOINT: POST /api/viewedVideoSponsorTime
    if (request.method === "POST" && path === "/api/viewedVideoSponsorTime") {
      let body;
      try { body = await request.json(); } catch { return json({ error: "invalid json" }, 400); }
      const videoId = cleanVideoId(body.videoID || body.video_id);
      const segId = String(body.UUID || body.segment_id || "");
      if (!videoId || !segId) return json({ ok: true });
      const list = await readSegments(env, videoId);
      const seg = list.find((s) => s.id === segId);
      if (seg) {
        seg.views = (seg.views || 0) + 1;
        await writeSegments(env, videoId, list);
      }
      return json({ ok: true });
    }

    // 6. Legacy GET /api/v1/segments/:videoId (uses same chooseBestSegments filter!)
    const segMatch = path.match(/^\/api\/v1\/segments\/([^/]+)$/);
    if (request.method === "GET" && segMatch) {
      const videoId = cleanVideoId(decodeURIComponent(segMatch[1]));
      if (!videoId) return json({ error: "invalid video_id" }, 400);
      const all = await readSegments(env, videoId);
      const visible = chooseBestSegments(all).map(formatYTSBSegment);
      return json(
        { video_id: videoId, segments: visible },
        200,
        { "cache-control": "public, max-age=30" }
      );
    }

    // 7. Legacy POST /api/v1/segments
    if (request.method === "POST" && path === "/api/v1/segments") {
      let body;
      try { body = await request.json(); } catch { return json({ error: "invalid json" }, 400); }
      const videoId = cleanVideoId(body.video_id || body.videoID);
      if (!videoId) return json({ error: "invalid video_id" }, 400);
      const rawUser = String(body.device_id || body.userID || "anon").slice(0, 64);
      const userHash = (await sha256Hex(rawUser)).slice(0, 16);
      if (!(await checkRateLimit(env, userHash, "seg", 40))) {
        return json({ error: "rate limited" }, 429);
      }
      const res = await submitSingleSegment(env, {
        videoId,
        start: Number(body.start),
        end: Number(body.end),
        category: VALID_CATEGORIES.has(body.category) ? body.category : "sponsor",
        actionType: body.actionType || "skip",
        source: typeof body.source === "string" && body.source.length <= 32 ? body.source : "community",
        language: ["ru", "uk", "en"].includes(body.language) ? body.language : "ru",
        confidence: Math.min(1.0, Math.max(0.5, Number(body.confidence) || 0.85)),
        userHash,
        videoDuration: Math.max(0, Number(body.video_duration || body.videoDuration || 0)),
      });
      if (res.error) return json({ error: res.error }, res.status);
      return json({ ok: true, merged: res.merged, segment: res.segment }, res.status);
    }

    // 8. GET /api/v1/learned — ONLY returns entropy-verified audio fingerprints & phrases!
    if (request.method === "GET" && path === "/api/v1/learned") {
      const doc = await readLearned(env);
      return json(doc, 200, { "cache-control": "public, max-age=60" });
    }

    // 9. POST /api/v1/learn — strictly rejects silent/corrupted audio fingerprints!
    if (request.method === "POST" && path === "/api/v1/learn") {
      let body;
      try { body = await request.json(); } catch { return json({ error: "invalid json" }, 400); }
      const deviceId = String(body.device_id || "anon").slice(0, 64);
      if (!(await checkRateLimit(env, deviceId, "learn", 30))) {
        return json({ error: "rate limited" }, 429);
      }

      const category = VALID_CATEGORIES.has(body.category) ? body.category : "sponsor";
      const doc = await readLearned(env);
      let learnedFP = false;
      let addedPhrases = 0;

      const dur = Number(body.duration) || 10;
      if (typeof body.fp_b64 === "string" && isValidAudioFingerprint(body.fp_b64, dur)) {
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
          if (doc.fingerprints.length > 64) {
            doc.fingerprints.sort((a, b) => (b.votes || 1) - (a.votes || 1) || (b.created_at || 0) - (a.created_at || 0));
            doc.fingerprints = doc.fingerprints.slice(0, 64);
          }
        }
        learnedFP = true;
      }

      if (Array.isArray(body.phrases)) {
        for (const rawP of body.phrases.slice(0, 10)) {
          const p = String(rawP || "").toLowerCase().replace(/ё/g, "е").replace(/\s+/g, " ").trim();
          if (p.length < 5 || p.length > 48 || STOP_PHRASES.has(p)) continue;
          const ex = doc.phrases.find((x) => x.phrase === p);
          if (ex) {
            ex.votes = (ex.votes || 1) + 1;
            ex.updated_at = Date.now();
          } else {
            doc.phrases.push({ phrase: p, category, votes: 1, created_at: Date.now() });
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

    return json({ error: "not found" }, 404);
  },
};
