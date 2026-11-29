# MeowTok Patcher (Windows / macOS / Linux)

Кроссплатформенный патчер от **m3owmeres**, который вшивает мод **MeowTok** в любой расшифрованный `TikTok.ipa` и выдаёт готовый `MeowTok.ipa` без Xcode и без сторонних зависимостей (только Python 3).

## 1. Веб-интерфейс (самый простой способ)

```bash
python meowtok-patcher/web_patcher.py
```

Откроется `http://127.0.0.1:8787`:
1. Перетащи расшифрованный `TikTok.ipa` (или вставь прямую ссылку).
2. Выбери локальный `meowtok-mod-*.zip` / `MeowTok.dylib` или оставь `m3owmeres/MeowTok` для автозагрузки с GitHub Releases.
3. Нажми **«Собрать MeowTok.ipa»** и скачай готовый `.ipa`.

## 2. Командная строка (CLI)

```bash
# С локальным пакетом мода
python meowtok-patcher/meowtok_patcher.py \
  --ipa TikTok_47.9.0.ipa \
  --mod meowtok-mod-1.0.0.zip \
  --output MeowTok_1.0.0.ipa

# С автозагрузкой последнего релиза MeowTok с GitHub
python meowtok-patcher/meowtok_patcher.py \
  --ipa TikTok_47.9.0.ipa \
  --github m3owmeres/MeowTok \
  --output MeowTok.ipa

# Оставить расширения (для TrollStore / платного сертификата)
python meowtok-patcher/meowtok_patcher.py \
  --ipa TikTok_47.9.0.ipa \
  --mod meowtok-mod-1.0.0.zip \
  --keep-extensions \
  --output MeowTok_TrollStore.ipa
```

## Установка полученного MeowTok.ipa на iPhone
- **AltStore / SideStore** (бесплатный Apple ID): используй режим по умолчанию (с удалением расширений).
- **TrollStore / ESign / Feather / KSign**: можно использовать `--keep-extensions`.

---
© 2026 m3owmeres (@m3owmeres) · GNU GPL v3 · Использует код SkyTok — © @nebeesny (небесный)
