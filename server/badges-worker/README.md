# skytok badges server (Cloudflare Worker + KV)

Replaces the GitHub `badges.json`. Free tier is plenty (100k reads/day).

1. Free account at https://dash.cloudflare.com/sign-up (no card needed).
2. In this folder:
   ```
   npx wrangler login
   npx wrangler deploy
   npx wrangler secret put WRITE_TOKENS
   ```
   `WRITE_TOKENS` = one or more long random strings, comma-separated (one per person allowed to grant badges).
   Generate one: `node -e "console.log(require('crypto').randomBytes(24).toString('hex'))"`
3. Deploy prints `https://skytok-badges.<you>.workers.dev`. The mod's feed URL is that + `/badges.json`.
   Put it in `CLDRegistry.m` (`CLDBadgesFeedURL`) and rebuild, or set it on the device:
   Admin panel → «Сервер значков».
4. In the mod: Admin panel → «Токен сервера» → paste one of the `WRITE_TOKENS`.
