# MeowPatcher 2.0

Оригинальный iOS-патчер для **MeowTok** (© 2026 `@m3owmeres`, GNU GPL v3).

## Возможности
- Загрузка актуальных релизов `meowtok-mod.zip` напрямую с GitHub Releases (`MrNoCat/MeowTok`) или выбор локального `.zip`
- Внедрение `MeowTok.dylib`, `CydiaSubstrate.framework` (ElleKit), ресурсов и слияние `Info.plist` прямо на iPhone
- Кастомизация названия приложения, Bundle ID, иконки (из Фото), удаление PlugIns, включение «Файлов» (`UIFileSharingEnabled`) и режим TrollStore (`TSBundlePreSigned`)
- Подпись своим сертификатом (`.p12` + `.mobileprovision`) через встроенный open-source `zsign` или экспорт в Ad-Hoc для SideStore / AltStore / TrollStore / ESign
- Библиотека готовых `.ipa` (видна в приложении «Файлы» → `MeowPatcher/MeowTok-IPAs`)

## Сборка
```bash
bash patcher/scripts/setup-toolchain.sh
bash patcher/scripts/build-patcher.sh
```
