$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

Write-Host "=== 1/4: Вход в Cloudflare ===" -ForegroundColor Cyan
npx -y wrangler login

Write-Host "`n=== 2/4: Создание KV-хранилища BADGES ===" -ForegroundColor Cyan
$kvOut = npx -y wrangler kv namespace create BADGES 2>&1 | Out-String
Write-Host $kvOut
if ($kvOut -match 'id\s*=\s*"([a-f0-9]+)"') {
    $kvId = $Matches[1]
    $toml = Get-Content "wrangler.toml" -Raw
    $toml = $toml -replace 'id\s*=\s*"[^"]+"', "id = `"$kvId`""
    Set-Content "wrangler.toml" $toml -NoNewline
    Write-Host "KV ID сохранён в wrangler.toml: $kvId" -ForegroundColor Green
} else {
    Write-Host "Если KV уже был создан ранее, проверь id в wrangler.toml." -ForegroundColor Yellow
}

Write-Host "`n=== 3/4: Деплой воркера meowtok-badges ===" -ForegroundColor Cyan
$deployOut = npx -y wrangler deploy 2>&1 | Out-String
Write-Host $deployOut

Write-Host "`n=== 4/4: Генерация секретного токена WRITE_TOKENS ===" -ForegroundColor Cyan
$token = node -e "console.log(require('crypto').randomBytes(24).toString('hex'))"
$token | npx -y wrangler secret put WRITE_TOKENS

Write-Host "`n=============================================" -ForegroundColor Green
if ($deployOut -match '(https://meowtok-badges\.[^\s]+\.workers\.dev)') {
    $url = $Matches[1] + "/badges.json"
    Write-Host "ТВОЙ СЕРВЕР ЗНАЧКОВ (пришли его в чат):" -ForegroundColor Green
    Write-Host "  $url" -ForegroundColor White
}
Write-Host "ТВОЙ СЕКРЕТНЫЙ ТОКЕН (вставь в Админ-панель -> Токен сервера, никому не давай):" -ForegroundColor Yellow
Write-Host "  $token" -ForegroundColor White
Write-Host "=============================================" -ForegroundColor Green
