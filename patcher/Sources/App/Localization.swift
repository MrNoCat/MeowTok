// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import Foundation

/// App language, chosen in Settings (default English). Independent of the iOS language.
enum AppLanguage: String, CaseIterable, Identifiable {
    case en, ru, be, uk

    var id: String { rawValue }

    /// Shown in the picker in the language itself.
    var nativeName: String {
        switch self {
        case .en: return "English"
        case .ru: return "Русский"
        case .be: return "Беларуская"
        case .uk: return "Українська"
        }
    }

    var locale: Locale {
        switch self {
        case .en: return Locale(identifier: "en_US")
        case .ru: return Locale(identifier: "ru_RU")
        case .be: return Locale(identifier: "be_BY")
        case .uk: return Locale(identifier: "uk_UA")
        }
    }
}

/// Russian source text is the key (the app was written in Russian); en/be/uk look it up in their tables.
/// A key missing from a table falls back to English, then to Russian — `scripts/check-l10n.py` keeps them complete.
enum L10n {
    static let key = "app.language"
    private static let lock = NSLock()
    private static var _language: AppLanguage = UserDefaults.standard.string(forKey: key).flatMap(AppLanguage.init) ?? .en

    static var language: AppLanguage {
        get { lock.lock(); defer { lock.unlock() }; return _language }
        set {
            lock.lock()
            _language = newValue
            lock.unlock()
            UserDefaults.standard.set(newValue.rawValue, forKey: key)
        }
    }

    static func lookup(_ ru: String) -> String {
        let lang = language
        switch lang {
        case .ru: return ru
        case .en: return Strings.en[ru] ?? ru
        case .be: return Strings.be[ru] ?? Strings.en[ru] ?? ru
        case .uk: return Strings.uk[ru] ?? Strings.en[ru] ?? ru
        }
    }

    /// zsign bridge messages are produced in Russian by C++ (tests match them): translate line by line,
    /// whole-line keys first, then the few templates with values inside.
    static func bridge(_ text: String) -> String {
        guard language != .ru else { return text }
        return text.split(separator: "\n", omittingEmptySubsequences: false).map { raw -> String in
            let line = String(raw)
            if Strings.en[line] != nil { return lookup(line) }
            for (pattern, key) in bridgeTemplates {
                guard let re = try? NSRegularExpression(pattern: pattern),
                      let m = re.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) else { continue }
                let args: [String] = (1..<m.numberOfRanges).compactMap {
                    Range(m.range(at: $0), in: line).map { String(line[$0]) }
                }
                return T(key, args)
            }
            return line
        }.joined(separator: "\n")
    }

    private static let bridgeTemplates: [(String, String)] = [
        ("^Не найден исполняемый файл приложения \\((.*)\\)$", "Не найден исполняемый файл приложения (%@)"),
        ("^Пропущено расширение мода: (.*)$", "Пропущено расширение мода: %@"),
        ("^Пропущена URL-схема мода: (.*)$", "Пропущена URL-схема мода: %@"),
        ("^Это не TikTok \\((.*)\\) — мод рассчитан на com\\.zhiliaoapp\\.musically\\.$",
         "Это не TikTok (%@) — мод рассчитан на com.zhiliaoapp.musically."),
        ("^Мод собран под TikTok (.*), а выбран (.*)\\. Хуки могут не сработать; лого на экране запуска пропущено\\.$",
         "Мод собран под TikTok %@, а выбран %@. Хуки могут не сработать; лого на экране запуска пропущено."),
        ("^«(.*)» не найдено в (.*) — этот элемент оформления пропущен\\.$",
         "«%@» не найдено в %@ — этот элемент оформления пропущен."),
        ("^(\\d+) файл\\(ов\\) оформления не подошли к этой сборке TikTok и пропущены\\.$",
         "%@ файл(ов) оформления не подошли к этой сборке TikTok и пропущены."),
    ]
}

/// Localized text for a Russian source string.
func T(_ ru: String) -> String { L10n.lookup(ru) }

/// Localized format: every placeholder in the key is `%@` and every argument is a String.
func T(_ ru: String, _ args: String...) -> String { T(ru, args) }

/// Safe `%@` / `%%` formatter: never invokes C varargs (`NSString stringWithFormat:`),
/// so a stray `%` or argument count mismatch can never cause an `EXC_BAD_ACCESS` crash.
func T(_ ru: String, _ args: [String]) -> String {
    let template = L10n.lookup(ru)
    guard !args.isEmpty || template.contains("%%") else { return template }
    var out = ""
    out.reserveCapacity(template.count + args.count * 12)
    var i = template.startIndex
    var argIndex = 0
    while i < template.endIndex {
        let ch = template[i]
        let next = template.index(after: i)
        if ch == "%", next < template.endIndex {
            let spec = template[next]
            if spec == "@" {
                if argIndex < args.count {
                    out.append(args[argIndex])
                    argIndex += 1
                }
                i = template.index(after: next)
                continue
            } else if spec == "%" {
                out.append("%")
                i = template.index(after: next)
                continue
            }
        }
        out.append(ch)
        i = next
    }
    return out
}
