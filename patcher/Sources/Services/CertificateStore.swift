// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import Foundation
import Security

/// TikTok's own bundle id. Keeping it preserves the Keychain session (login) and lets the patched app
/// update over the installed one; any other id logs out on every launch (PROJECT_CONTEXT §7b).
let tiktokBundleID = "com.zhiliaoapp.musically"

struct ProvisionInfo: Equatable {
    let name: String
    let teamID: String
    let teamName: String
    let appID: String            // e.g. "ABCDE12345.*" or "ABCDE12345.com.zhiliaoapp.musically"
    let expires: Date
    let deviceCount: Int?        // nil = ProvisionsAllDevices (enterprise)
    let isDevelopment: Bool
    let developerCertificates: [Data]

    /// Bundle-id part of application-identifier.
    var appIDPattern: String {
        guard let dot = appID.firstIndex(of: ".") else { return appID }
        return String(appID[appID.index(after: dot)...])
    }

    func allows(bundleID: String) -> Bool {
        guard !bundleID.isEmpty else { return false }
        let p = appIDPattern
        if p == "*" { return true }
        if p.hasSuffix(".*") { return bundleID.hasPrefix(String(p.dropLast(1))) }
        if p.hasSuffix("*") { return bundleID.hasPrefix(String(p.dropLast(1))) }
        return p == bundleID
    }

    static func parse(_ data: Data) throws -> ProvisionInfo {
        // A .mobileprovision is a CMS envelope around an XML plist; the plist bytes are stored verbatim.
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex)
        else { throw SigningError.badProvision(T("Это не .mobileprovision (не найден plist внутри).")) }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let dict = try PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
        else { throw SigningError.badProvision(T("Профиль повреждён.")) }
        let ent = dict["Entitlements"] as? [String: Any] ?? [:]
        guard let appID = ent["application-identifier"] as? String,
              let team = (dict["TeamIdentifier"] as? [String])?.first,
              let exp = dict["ExpirationDate"] as? Date
        else { throw SigningError.badProvision(T("В профиле нет application-identifier / TeamIdentifier / срока.")) }
        let all = dict["ProvisionsAllDevices"] as? Bool ?? false
        return ProvisionInfo(
            name: dict["Name"] as? String ?? T("Профиль"),
            teamID: team,
            teamName: dict["TeamName"] as? String ?? team,
            appID: appID,
            expires: exp,
            deviceCount: all ? nil : (dict["ProvisionedDevices"] as? [String])?.count ?? 0,
            isDevelopment: ent["get-task-allow"] as? Bool ?? false,
            developerCertificates: dict["DeveloperCertificates"] as? [Data] ?? []
        )
    }
}

struct SigningIdentity: Equatable {
    let certificateName: String
    let provision: ProvisionInfo

    var isExpired: Bool { provision.expires < Date() }

    var daysLeft: Int {
        max(0, Calendar.current.dateComponents([.day], from: Date(), to: provision.expires).day ?? 0)
    }
}

enum SigningError: LocalizedError {
    case badPassword, badP12(String), badProvision(String), certNotInProfile, expired(Date),
         bundleNotAllowed(String, String), keychain(OSStatus), notConfigured, signFailed(String)

    var errorDescription: String? {
        switch self {
        case .badPassword:
            return T("Неверный пароль от .p12. Если пароля нет — оставь поле пустым.")
        case .badP12(let s):
            return T("Не удалось открыть .p12: %@. Нужен файл с сертификатом и закрытым ключом.", s)
        case .badProvision(let why):
            return why
        case .certNotInProfile:
            return T("Сертификат из .p12 не входит в этот профиль. Нужна пара из одного аккаунта разработчика.")
        case .expired(let d):
            return T("Профиль истёк %@. Выпусти новый и импортируй снова.", Format.date(d))
        case .bundleNotAllowed(let pattern, let wanted):
            return T("Профиль выписан на «%@», а приложение собирается с bundle ID %@. Нужен wildcard-профиль (TEAM.*) или профиль именно на %@ — либо поменяй bundle ID в параметрах патча.", pattern, wanted, wanted)
        case .keychain(let s):
            return T("Keychain отказал (код %@).", String(s))
        case .notConfigured:
            return T("Сначала добавь сертификат: вкладка «Сертификат».")
        case .signFailed(let why):
            return T("Подпись не удалась: %@", why)
        }
    }
}

/// Keeps the .p12, its password and the .mobileprovision in this device's Keychain only
/// (WhenUnlockedThisDeviceOnly: not in backups, not synced). Nothing here ever touches the network.
enum CertificateStore {
    private static let service = "com.m3owmeres.meowpatcher.signing"
    private enum Item: String { case p12, password, provision, bundle }

    private struct StoredBundle: Codable {
        let p12: Data
        let password: String
        let provision: Data
    }

    struct Materialized {
        let dir: URL
        let p12: URL
        let provision: URL
        let password: String
        func wipe() { try? FileManager.default.removeItem(at: dir) }
    }

    enum P12Probe: Equatable {
        case unlocked(name: String)
        case needsPassword
        case invalid(String)
    }

    private struct InspectResult {
        let rc: Int32
        let name: String
        let certDER: Data
    }

    private static func inspectRaw(p12: Data, password: String) -> InspectResult {
        guard !p12.isEmpty else { return InspectResult(rc: -1, name: "", certDER: Data()) }
        var cn = [CChar](repeating: 0, count: 256)
        var der = [UInt8](repeating: 0, count: 16 * 1024)
        var derLen: Int32 = 0
        var rc = p12.withUnsafeBytes { raw -> Int32 in
            guard let ptr = raw.baseAddress else { return -1 }
            return ct_p12_inspect(ptr, Int32(p12.count), password, &cn, Int32(cn.count), &der, Int32(der.count), &derLen)
        }
        if rc == 0 && Int(derLen) > der.count && Int(derLen) <= 128 * 1024 {
            der = [UInt8](repeating: 0, count: Int(derLen))
            var retryLen: Int32 = 0
            rc = p12.withUnsafeBytes { raw -> Int32 in
                guard let ptr = raw.baseAddress else { return -1 }
                return ct_p12_inspect(ptr, Int32(p12.count), password, &cn, Int32(cn.count), &der, Int32(der.count), &retryLen)
            }
            derLen = retryLen
        }
        let clampedLen = max(0, min(Int(derLen), der.count))
        let certDER = Data(der.prefix(clampedLen))
        let name = String(cString: cn)
        return InspectResult(rc: rc, name: name, certDER: certDER)
    }

    /// Probes a picked .p12 immediately so password-free certificates never show a password prompt.
    static func probeP12(_ p12: Data) -> P12Probe {
        let res = inspectRaw(p12: p12, password: "")
        switch res.rc {
        case 0: return .unlocked(name: res.name.isEmpty ? T("Сертификат") : res.name)
        case -2: return .needsPassword
        case -1: return .invalid(T("это не файл .p12"))
        default: return .invalid(T("внутри нет пары «сертификат + закрытый ключ»"))
        }
    }

    private static func inspectWithFallbacks(p12: Data, password: String) -> (InspectResult, String) {
        var res = inspectRaw(p12: p12, password: password)
        if res.rc == 0 { return (res, password) }
        if res.rc == -2 {
            // Handle accidental leading/trailing spaces or newlines when pasting a password from Telegram.
            let trimmed = password.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed != password {
                res = inspectRaw(p12: p12, password: trimmed)
                if res.rc == 0 { return (res, trimmed) }
            }
            // If the .p12 actually has no password, never reject it because of stale text in the field.
            if !password.isEmpty {
                let emptyRes = inspectRaw(p12: p12, password: "")
                if emptyRes.rc == 0 { return (emptyRes, "") }
            }
        }
        return (res, password)
    }

    /// Validates everything up front so the user hears about a wrong password now, not after a 500 MB download.
    static func validate(p12: Data, password: String, provision: Data, allowExpired: Bool = false) throws -> SigningIdentity {
        let (identity, _) = try validateAndResolve(p12: p12, password: password, provision: provision, allowExpired: allowExpired)
        return identity
    }

    private static func validateAndResolve(p12: Data, password: String, provision: Data, allowExpired: Bool = false) throws -> (SigningIdentity, String) {
        let info = try ProvisionInfo.parse(provision)
        if !allowExpired && info.expires < Date() { throw SigningError.expired(info.expires) }

        guard !p12.isEmpty else { throw SigningError.badP12(T("это не файл .p12")) }
        // OpenSSL, not SecPKCS12Import: iOS rejects AES-encrypted (OpenSSL 3) and password-less .p12 files
        // with errSecDecode (-26275), although zsign signs with them fine.
        let (res, resolvedPassword) = inspectWithFallbacks(p12: p12, password: password)
        switch res.rc {
        case 0: break
        case -1: throw SigningError.badP12(T("это не файл .p12"))
        case -2: throw SigningError.badPassword
        default: throw SigningError.badP12(T("внутри нет пары «сертификат + закрытый ключ»"))
        }
        if !res.certDER.isEmpty && !info.developerCertificates.isEmpty && !info.developerCertificates.contains(res.certDER) {
            throw SigningError.certNotInProfile
        }
        let identity = SigningIdentity(certificateName: res.name.isEmpty ? T("Сертификат") : res.name, provision: info)
        return (identity, resolvedPassword)
    }

    static func save(p12: Data, password: String, provision: Data) throws -> SigningIdentity {
        let (identity, resolvedPassword) = try validateAndResolve(p12: p12, password: password, provision: provision)
        // Atomic single Keychain item prevents partial/mismatched credentials if a save fails mid-way.
        let payload = try PropertyListEncoder().encode(StoredBundle(p12: p12, password: resolvedPassword, provision: provision))
        try write(.bundle, payload)
        // Clean up legacy split items so only the atomic bundle remains.
        for legacy in [Item.p12, .password, .provision] {
            deleteItem(legacy)
        }
        return identity
    }

    private static func readStoredBundle() -> (StoredBundle?, OSStatus) {
        let (blob, bs) = readWithStatus(.bundle)
        if bs == errSecSuccess, let blob,
           let decoded = try? PropertyListDecoder().decode(StoredBundle.self, from: blob) {
            return (decoded, errSecSuccess)
        }
        if bs != errSecSuccess && bs != errSecItemNotFound {
            return (nil, bs)
        }
        // Fallback for legacy 3-item Keychain storage.
        let (p12, s1) = readWithStatus(.p12)
        let (pw, s2) = readWithStatus(.password)
        let (prov, s3) = readWithStatus(.provision)
        for st in [s1, s2, s3] where st != errSecSuccess && st != errSecItemNotFound {
            return (nil, st)
        }
        guard let p12, let pw, let prov else { return (nil, errSecItemNotFound) }
        return (StoredBundle(p12: p12, password: String(decoding: pw, as: UTF8.self), provision: prov), errSecSuccess)
    }

    static func load() -> SigningIdentity? {
        let (stored, _) = readStoredBundle()
        guard let stored else { return nil }
        // An expired profile is still shown (with a warning) instead of pretending nothing is stored.
        return try? validate(p12: stored.p12, password: stored.password, provision: stored.provision, allowExpired: true)
    }

    private static func deleteItem(_ item: Item) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: item.rawValue]
        SecItemDelete(q as CFDictionary)
    }

    static func remove() {
        for item in [Item.bundle, .p12, .password, .provision] {
            deleteItem(item)
        }
    }

    /// Writes the credentials to a private temp folder with complete file protection for zsign,
    /// which reads files by path. The caller must call `wipe()` right after signing.
    static func materialize() throws -> Materialized {
        let (stored, status) = readStoredBundle()
        if status != errSecSuccess && status != errSecItemNotFound {
            throw SigningError.keychain(status)
        }
        guard let stored else {
            throw SigningError.notConfigured
        }
        _ = try validate(p12: stored.p12, password: stored.password, provision: stored.provision)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sign-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.complete])
        let p12URL = dir.appendingPathComponent("cert.p12")
        let provURL = dir.appendingPathComponent("embedded.mobileprovision")
        do {
            try stored.p12.write(to: p12URL, options: [.completeFileProtection, .atomic])
            try stored.provision.write(to: provURL, options: [.completeFileProtection, .atomic])
        } catch {
            try? FileManager.default.removeItem(at: dir)
            throw error
        }
        return Materialized(dir: dir, p12: p12URL, provision: provURL, password: stored.password)
    }

    private static func write(_ item: Item, _ data: Data) throws {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: item.rawValue]
        let attrs: [String: Any] = [kSecValueData as String: data,
                                    kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        var s = SecItemUpdate(q as CFDictionary, attrs as CFDictionary)
        if s == errSecItemNotFound {
            var add = q
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            s = SecItemAdd(add as CFDictionary, nil)
        }
        if s != errSecSuccess { throw SigningError.keychain(s) }
    }

    private static func readWithStatus(_ item: Item) -> (Data?, OSStatus) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: item.rawValue,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        guard status == errSecSuccess else { return (nil, status) }
        return (out as? Data, status)
    }

    private static func read(_ item: Item) -> Data? {
        readWithStatus(item).0
    }
}
