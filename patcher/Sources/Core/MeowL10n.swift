// MeowPatcher — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
import Foundation
import SwiftUI

final class MeowL10n: ObservableObject {
    static let shared = MeowL10n()

    enum Lang: String, CaseIterable, Identifiable {
        case ru, en
        var id: String { rawValue }
        var title: String { self == .ru ? "Русский" : "English" }
    }

    @Published var lang: Lang {
        didSet { UserDefaults.standard.set(lang.rawValue, forKey: "meowpatcher.lang") }
    }

    private init() {
        if let saved = UserDefaults.standard.string(forKey: "meowpatcher.lang"),
           let parsed = Lang(rawValue: saved) {
            self.lang = parsed
        } else {
            let sys = Locale.preferredLanguages.first?.lowercased() ?? "ru"
            self.lang = sys.hasPrefix("ru") || sys.hasPrefix("uk") || sys.hasPrefix("be") ? .ru : .en
        }
    }

    func tr(_ ru: String) -> String {
        if lang == .ru { return ru }
        return Self.enTable[ru] ?? ru
    }

    static let enTable: [String: String] = [
        "Патчер": "Patcher",
        "Готовые IPA": "Built IPAs",
        "Настройки": "Settings",
        "Последний релиз MeowTok": "Latest MeowTok Release",
        "Обновить": "Refresh",
        "Проверка релизов…": "Checking releases…",
        "Скачан": "Downloaded",
        "Скачать мод": "Download Mod",
        "Что нового": "What's New",
        "Версия мода": "Mod Version",
        "Исходный TikTok IPA": "Source TikTok IPA",
        "Выбрать TikTok .ipa": "Select TikTok .ipa",
        "Заменить": "Replace",
        "Нужен расшифрованный TikTok 48.0.0 .ipa": "Requires decrypted TikTok 48.0.0 .ipa",
        "Нужен расшифрованный TikTok .ipa или релиз на GitHub": "Requires a decrypted TikTok .ipa or a GitHub release",
        "Скачивание TikTok IPA с GitHub…": "Downloading TikTok IPA from GitHub…",
        "Из GitHub": "From GitHub",
        "Параметры сборки": "Build Options",
        "Название приложения": "App Display Name",
        "Оставить TikTok": "Keep TikTok",
        "Bundle ID": "Bundle ID",
        "Оставить стандартный": "Keep default",
        "Удалить расширения (PlugIns)": "Strip PlugIns / Extensions",
        "Доступ к файлам (Files)": "Enable File Sharing",
        "Режим TrollStore (PreSigned)": "TrollStore Mode (PreSigned)",
        "Своя иконка приложения": "Custom App Icon",
        "Выбрать из фото": "Pick from Photos",
        "Сбросить": "Reset",
        "Собрать MeowTok.ipa": "Build MeowTok.ipa",
        "Сборка выполняется…": "Building…",
        "Готово! IPA сохранён": "Done! IPA Saved",
        "Поделиться / Установить": "Share / Install",
        "Распаковка TikTok IPA…": "Extracting TikTok IPA…",
        "Распаковка пакета MeowTok…": "Extracting MeowTok package…",
        "Внедрение MeowTok.dylib и ресурсов…": "Injecting MeowTok.dylib & resources…",
        "Подпись приложения…": "Signing app bundle…",
        "Упаковка MeowTok.ipa…": "Packing MeowTok.ipa…",
        "Пока нет собранных IPA": "No built IPAs yet",
        "Собранные файлы появятся здесь и в приложении «Файлы» → MeowPatcher.": "Built files appear here and in the Files app → MeowPatcher.",
        "Удалить": "Delete",
        "Поделиться": "Share",
        "Подпись сертификатом": "Certificate Signing",
        "Без сертификата (Ad-Hoc)": "No Certificate (Ad-Hoc)",
        "Подходит для SideStore, AltStore, TrollStore, ESign": "Works with SideStore, AltStore, TrollStore, ESign",
        "Импорт .p12": "Import .p12",
        "Импорт .mobileprovision": "Import .mobileprovision",
        "Пароль от .p12": "Password for .p12",
        "Удалить сертификат": "Remove Certificate",
        "Язык интерфейса": "Interface Language",
        "Акцентный цвет": "Accent Color",
        "Очистить кэш загрузок": "Clear Download Cache",
        "Кэш очищен": "Cache cleared",
        "Журнал сборки": "Build Log",
        "О приложении": "About",
        "Автор: @m3owmeres · Оригинальный патчер MeowTok": "By @m3owmeres · Original MeowTok Patcher",
        "Локальный мод (.zip)": "Local mod (.zip)",
        "Использовать локальный .zip": "Use local .zip",
        "Готов к сборке": "Ready to build",
        "Ошибка": "Error",
        "Ок": "OK",
        "Отмена": "Cancel",
        "Сохранить": "Save",
        "Активный сертификат": "Active Certificate",
        "Профиль загружен": "Provisioning profile loaded",
        "Профиль не выбран": "No provisioning profile",
        "Открыть GitHub": "Open GitHub",
        "Сжатие IPA": "IPA Compression",
        "Быстро (без сжатия)": "Fast (Store)",
        "Сбалансировано": "Balanced",
        "Распаковка": "Extract",
        "Патч": "Patch",
        "Подпись": "Sign",
        "Упаковка": "Pack",
        "Собрано на устройстве": "Built on device",
        "Кастомизация, бейджи, без рекламы и водяных знаков": "Customization, badges, ad-free & no watermarks",
    ]
}

func L(_ key: String) -> String {
    MeowL10n.shared.tr(key)
}
