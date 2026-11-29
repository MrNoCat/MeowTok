// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 0.91: SkyTok moved off Workers KV (its daily read limit took the feed and the badges down) to its own
// server, https://skytok.site (server/vps). Both old workers (skytok-releases, skytok-badges) now run only this:
// every request is sent there with the same path and query. 308 keeps the method and body (PUT / POST / DELETE),
// so old mod and patcher builds keep working until they update. No KV is touched.
export default {
  async fetch(request) {
    const url = new URL(request.url);
    return new Response(null, {
      status: 308,
      headers: { location: `https://skytok.site${url.pathname}${url.search}`, "cache-control": "public, max-age=3600" },
    });
  },
};
