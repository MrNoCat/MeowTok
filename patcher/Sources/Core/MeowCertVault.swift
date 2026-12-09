// MeowPatcher — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
import Foundation
import Security

final class MeowCertVault: ObservableObject {
    static let shared = MeowCertVault()

    @Published var certCommonName: String?
    @Published var certExpiry: String?
    @Published var hasProvision: Bool = false
    @Published var lastError: String?

    private let keychainService = "com.m3owmeres.meowpatcher.cert"
    private let keychainAccount = "p12password"

    var vaultDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("CertVault", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    var p12URL: URL { vaultDir.appendingPathComponent("signing.p12") }
    var provisionURL: URL { vaultDir.appendingPathComponent("embedded.mobileprovision") }

    var isReadyForSigning: Bool {
        certCommonName != nil && hasProvision && FileManager.default.fileExists(atPath: p12URL.path)
    }

    private init() {
        reloadStatus()
    }

    func reloadStatus() {
        hasProvision = FileManager.default.fileExists(atPath: provisionURL.path)
        guard let data = try? Data(contentsOf: p12URL) else {
            certCommonName = nil
            certExpiry = nil
            return
        }
        let pw = loadPassword() ?? ""
        var cnBuf = [CChar](repeating: 0, count: 256)
        var expBuf = [CChar](repeating: 0, count: 128)
        let rc = data.withUnsafeBytes { raw -> Int32 in
            mp_inspect_p12(raw.baseAddress, Int32(data.count), pw, &cnBuf, Int32(cnBuf.count), &expBuf, Int32(expBuf.count))
        }
        if rc == 0 {
            let cn = String(cString: cnBuf)
            let exp = String(cString: expBuf)
            certCommonName = cn.isEmpty ? "Certificate" : cn
            certExpiry = exp.isEmpty ? nil : exp
        } else {
            certCommonName = nil
            certExpiry = nil
        }
    }

    func importP12(from url: URL, password: String) -> Bool {
        lastError = nil
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            lastError = "Cannot read .p12 file"
            return false
        }
        var cnBuf = [CChar](repeating: 0, count: 256)
        var expBuf = [CChar](repeating: 0, count: 128)
        let rc = data.withUnsafeBytes { raw -> Int32 in
            mp_inspect_p12(raw.baseAddress, Int32(data.count), password, &cnBuf, Int32(cnBuf.count), &expBuf, Int32(expBuf.count))
        }
        if rc != 0 {
            switch rc {
            case -2: lastError = "Неверный пароль от .p12"
            case -3: lastError = "В .p12 нет пары сертификат + ключ"
            default: lastError = "Файл не является корректным PKCS#12 (.p12)"
            }
            return false
        }
        do {
            try data.write(to: p12URL, options: .atomic)
            savePassword(password)
            reloadStatus()
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    func importProvision(from url: URL) -> Bool {
        lastError = nil
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            try data.write(to: provisionURL, options: .atomic)
            reloadStatus()
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    func clearAll() {
        try? FileManager.default.removeItem(at: p12URL)
        try? FileManager.default.removeItem(at: provisionURL)
        deletePassword()
        reloadStatus()
    }

    func loadPassword() -> String? {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    private func savePassword(_ pw: String) {
        deletePassword()
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecValueData as String: Data(pw.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]
        SecItemAdd(q as CFDictionary, nil)
    }

    private func deletePassword() {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
        ]
        SecItemDelete(q as CFDictionary)
    }
}
