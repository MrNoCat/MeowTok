// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Skytok releases feed for Skytok Patcher (replaces the suspended GitHub repos).
// Read-only HTTPS from KV, filled by patcher/release/prepare-release.sh via `wrangler kv key put`:
//   releases.json          GitHub-release-shaped list the patcher decodes as-is
//   install/manifest.plist itms-services manifest -> http://127.0.0.1:47555/skytok.ipa (served by the patcher)
//   files/<name>           mod package / patcher IPA / emoji fonts (KV value limit 25 MiB)
//   tiktok/<TikTok-ver.ipa>  a TikTok IPA the owner chose to publish (~0.5 GB): stored as 24 MiB chunks
//                          tiktok/<name>/<i> + tiktok/<name>/meta {size, chunks}, streamed back in order
//                          (patcher/release/upload-tiktok.sh). Only what the owner uploads there is served.
//   beta/…                 beta channel and tester tokens — see beta.js
//   versions/status.json   1.2.0: {"revoked": {"<version>": {at, by}}, "updated"} — mod versions switched off
import { beta, readStatus } from "./beta.js";

const TYPES = {
  json: "application/json; charset=utf-8",
  plist: "text/xml; charset=utf-8",
  zip: "application/zip",
  ipa: "application/octet-stream",
  ttf: "font/ttf",
  otf: "font/otf",
};

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    const path = url.pathname.replace(/^\/+/, "");
    if (path.startsWith("beta/")) return beta(request, env, url, path.slice(5));   // beta.js: behind a token
    if (request.method !== "GET" && request.method !== "HEAD") {
      return new Response("method not allowed", { status: 405 });
    }
    // Per-install manifest: iOS checks the bundle id against the IPA, so the patcher asks for the one it
    // just signed (?bundle=…&title=…). The package URL is always the patcher's own 127.0.0.1 server.
    if (path === "install/manifest.plist" && url.searchParams.has("bundle")) {
      const bundle = url.searchParams.get("bundle");
      if (!/^[A-Za-z0-9][A-Za-z0-9.-]{0,154}$/.test(bundle)) return new Response("bad bundle id", { status: 400 });
      const xml = (s) => s.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
      const title = xml((url.searchParams.get("title") || "Skytok").slice(0, 64));
      const version = xml((url.searchParams.get("version") || "1.0").slice(0, 32));
      const plist = `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>items</key><array><dict>
<key>assets</key><array><dict><key>kind</key><string>software-package</string>
<key>url</key><string>http://127.0.0.1:47555/skytok.ipa</string></dict></array>
<key>metadata</key><dict><key>bundle-identifier</key><string>${bundle}</string>
<key>bundle-version</key><string>${version}</string><key>kind</key><string>software</string>
<key>title</key><string>${title}</string></dict>
</dict></array></dict></plist>
`;
      return new Response(request.method === "HEAD" ? null : plist,
        { headers: { "content-type": TYPES.plist, "cache-control": "no-store" } });
    }
    // 1.2.0: mod versions the owner switched off (patcher → beta.js admin/version-status). Public; the mod asks at
    // launch and every few hours, so it is never cached.
    if (path === "versions/status.json") {
      const body = JSON.stringify(await readStatus(env));
      return new Response(request.method === "HEAD" ? null : body,
        { headers: { "content-type": TYPES.json, "cache-control": "no-store", "access-control-allow-origin": "*" } });
    }
    if (path === "") {
      return new Response("Skytok releases feed: /releases.json", { headers: { "content-type": "text/plain" } });
    }
    const tk = path.match(/^tiktok\/(TikTok-[A-Za-z0-9._-]+\.ipa)$/);
    if (tk) return serveChunked(request, env, ctx, tk[1]);
    const allowed = path === "releases.json" || path === "install/manifest.plist" ||
      /^files\/[A-Za-z0-9._-]+\.(zip|ipa|ttf|otf)$/.test(path);   // ttf/otf: SkyTok's emoji fonts (0.61)
    if (!allowed) return new Response("not found", { status: 404 });

    const body = await env.RELEASES.get(path, "arrayBuffer");
    if (body === null) {
      // An empty feed is a valid answer, not an error: the patcher shows "no releases yet".
      if (path === "releases.json") return new Response("[]", { headers: { "content-type": TYPES.json } });
      return new Response("not found", { status: 404 });
    }
    const ext = path.split(".").pop();
    const headers = {
      "content-type": TYPES[ext] || "application/octet-stream",
      "cache-control": path.startsWith("files/") ? "public, max-age=86400" : "no-cache",
    };
    if (path.startsWith("files/")) {
      headers["content-disposition"] = `attachment; filename="${path.slice(6)}"`;
    }
    return new Response(request.method === "HEAD" ? null : body, { headers });
  },
};

// Streams the chunks one after another; the response has the full Content-Length (FixedLengthStream),
// so the patcher's progress bar and its SHA-256 check work as for any file.
async function serveChunked(request, env, ctx, name) {
  const meta = await env.RELEASES.get(`tiktok/${name}/meta`, "json");
  if (!meta || !(meta.size > 0) || !(meta.chunks > 0)) return new Response("not found", { status: 404 });
  const headers = {
    "content-type": "application/octet-stream",
    "content-disposition": `attachment; filename="${name}"`,
    "cache-control": "public, max-age=86400",
  };
  if (request.method === "HEAD") {
    return new Response(null, { headers: { ...headers, "content-length": String(meta.size) } });
  }
  const { readable, writable } = new FixedLengthStream(meta.size);
  ctx.waitUntil((async () => {
    try {
      for (let i = 0; i < meta.chunks; i++) {
        const part = await env.RELEASES.get(`tiktok/${name}/${i}`, "stream");
        if (part === null) throw new Error(`missing chunk ${i}`);
        await part.pipeTo(writable, { preventClose: true });
      }
      await writable.close();
    } catch (e) {
      await writable.abort(e);
    }
  })());
  return new Response(readable, { headers });
}
