# MeowTok

**MeowTok** — клиентская косметическая модификация (твик) для официального приложения **TikTok** на iOS.
Создатель и мейнтейнер: **m3owmeres** (`@m3owmeres`).

> Основано на открытом исходном коде SkyTok (GNU GPL v3):
> **Использует код SkyTok — © @nebeesny (небесный)**

## Что внутри

- **`src/`** — исходный код iOS-твика `MeowTok.dylib` (Theos / Objective-C / Logos):
  - оформление и дизайн-системы, кастомные акценты, шрифты, иконки приложения;
  - скачивание видео без водяных знаков, пропуск рекламы, режим-призрак, точные даты;
  - расширение для Safari (`MeowTokSafari.appex`, схема `meowtok://`);
  - отключены чужие серверные блокировки (`CLDIntegrity`, `CLDVersionGate` работают в fail-open режиме для локальных и пользовательских сборок).
- **`patcher/`** — нативное iOS-приложение **Meow Patcher** (SwiftUI + vendored `zsign`, bundle id `com.m3owmeres.meowpatcher`, схема `meowpatcher://`) для патча, подписи и установки прямо на iPhone.
- **`meowtok-patcher/`** — кроссплатформенный **MeowTok Patcher (CLI + Web UI)** на Python 3 (Windows / macOS / Linux, без сторонних зависимостей):
  - скачивает последний релиз `meowtok-mod-*.zip` / `MeowTok.dylib` с GitHub Releases (или берёт локальный файл);
  - принимает расшифрованный `.ipa` TikTok (локально или по прямой ссылке);
  - вшивает `MeowTok.dylib` + `CydiaSubstrate.framework` (Mach-O `LC_LOAD_WEAK_DYLIB`), настраивает `Info.plist`, название, Bundle ID, иконки, схему `meowtok://` и по желанию удаляет расширения для AltStore/SideStore;
  - отдаёт готовый `MeowTok.ipa` в один клик через браузер или CLI.
- **`.github/workflows/build.yml`** — автоматическая сборка `MeowTok.dylib`, `meowtok-mod-<ver>.zip` и `MeowPatcher_<ver>.ipa` в GitHub Actions.

## Быстрый старт: получить MeowTok.ipa через Patcher

### Вариант 1: Веб-патчер (Windows / macOS / Linux)
```bash
python meowtok-patcher/web_patcher.py
```
Откройте `http://127.0.0.1:8787` в браузере, выберите расшифрованный `TikTok.ipa` и пакет мода `meowtok-mod-*.zip` (или укажите репозиторий GitHub для автозагрузки) и нажмите **«Собрать MeowTok.ipa»**.

### Вариант 2: CLI-патчер
```bash
python meowtok-patcher/meowtok_patcher.py \
  --ipa TikTok.ipa \
  --mod meowtok-mod-1.0.0.zip \
  --output MeowTok.ipa \
  --name MeowTok \
  --strip-extensions
```
Или с автозагрузкой последнего релиза с GitHub:
```bash
python meowtok-patcher/meowtok_patcher.py \
  --ipa TikTok.ipa \
  --github m3owmeres/MeowTok \
  --output MeowTok.ipa
```

### Вариант 3: Сборка из исходников (Linux / GitHub Actions)
```bash
bash build/build.sh                                # → src/.theos/obj/arm64/MeowTok.dylib
bash build/repack.sh /path/to/TikTok.ipa           # → build/out/MeowTok_<ver>.ipa
bash patcher/scripts/build-patcher.sh              # → patcher/packages/com.m3owmeres.meowpatcher_<ver>.ipa
```

## Лицензия и атрибуция

Проект распространяется под лицензией **GNU GPL v3** (см. [`LICENSE`](LICENSE)).
- Автор и создатель MeowTok / Meow Patcher: **m3owmeres** (`@m3owmeres`).
- **Использует код SkyTok — © @nebeesny (небесный)** (согласно условиям GNU GPL v3 §7).

MeowTok не связан с ByteDance Ltd. и TikTok. «TikTok» — товарный знак правообладателя.
