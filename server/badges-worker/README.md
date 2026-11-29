# MeowTok Badges Server (Cloudflare Worker + KV)

Личный бесплатный сервер значков для **MeowTok** (до 100 000 запросов в день бесплатно, карта не нужна).

## Быстрый запуск (Windows PowerShell)

1. Создай бесплатный аккаунт на https://dash.cloudflare.com/sign-up (банковская карта не требуется).
2. Выполни в PowerShell:
   ```powershell
   powershell -ExecutionPolicy Bypass -File d:\Nyaahproject\MeowTok\server\badges-worker\deploy.ps1
   ```
3. Скрипт сам:
   - откроет вход в Cloudflare (`wrangler login`),
   - создаст хранилище `BADGES` (KV namespace) и пропишет его ID в `wrangler.toml`,
   - сгенерирует твой личный секретный токен (`WRITE_TOKENS`) и сохранит его в секретах воркера,
   - задеплоит воркер и выведет твой готовый адрес `https://meowtok-badges.<аккаунт>.workers.dev/badges.json` и токен!
4. Скинь этот URL (`https://meowtok-badges.<аккаунт>.workers.dev/badges.json`) в чат — он пропишется в `CLDBadgesFeedURL`, чтобы все пользователи MeowTok видели выданные тобой значки автоматически.
5. На **своём** iPhone в **MeowTok → Админ-панель → Токен сервера** вставь сгенерированный токен (никому его не показывай!).
