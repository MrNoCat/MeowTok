// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import Foundation
import Security

enum BetaRole: String, Decodable {
    case admin, tester
}

/// A tester token as the owner sees it in the list (the token itself is shown only once, at creation).
struct BetaToken: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
    let created: String?
    let bound: Bool
    let boundAt: String?
    let lastSeen: String?
    let revoked: Bool
}

enum BetaError: LocalizedError, Equatable {
    case badToken, revoked, otherDevice, forbidden, offline(String), server(String)
    /// 1.3.4: the beta goes by the account now (supporter / developer / owner badge, verified in MeowTok).
    case tokensOff, noSupport, verifyRequired, loginRequired

    /// The token itself is no good any more (not a network problem): forget it.
    var dropsToken: Bool {
        switch self {
        case .badToken, .revoked, .otherDevice, .tokensOff: return true
        default: return false
        }
    }

    /// The account simply has no beta (no badge, not verified, signed out): not an error to show.
    var noAccess: Bool {
        switch self {
        case .noSupport, .verifyRequired, .loginRequired: return true
        default: return false
        }
    }

    var errorDescription: String? {
        switch self {
        case .badToken: return T("Токен не подходит.")
        case .revoked: return T("Этот токен отозван.")
        case .otherDevice: return T("Этот токен уже привязан к другому устройству.")
        case .forbidden: return T("Это доступно только владельцу.")
        case .tokensOff: return T("Токены беты больше не работают: бета открывается сама тем, у кого есть значок саппорта.")
        case .noSupport: return T("Бета только для тех, у кого есть значок саппорта.")
        case .verifyRequired: return T("Подтверди аккаунт в MeowTok, затем войди в патчер заново.")
        case .loginRequired: return T("Войди в аккаунт ещё раз.")
        case .offline(let why): return T("Нет связи с сервером обновлений: %@", why)
        case .server(let code): return T("Сервер ответил: %@", code)
        }
    }
}

/// Beta channel client (server/releases-worker/beta.js). Every call carries the token and this device's id;
/// the server binds a tester token to the first device that uses it. The token and the device id live in this
/// device's Keychain only (ThisDeviceOnly: not in backups, not on other devices).
enum BetaAccess {
    private static let service = "com.m3owmeres.meowpatcher.beta"

    static var token: String? { read("token").map { String(decoding: $0, as: UTF8.self) } }

    /// 1.3.4 (owner 27.11: «убери токены беты, теперь она автоматически выдаётся всем, у кого есть саппорт»): what opens
    /// the beta channel — the owner's own token if this phone still keeps it, else the MeowPatcher account session.
    static var credential: String? { token ?? AccountAPI.session.map { "session:" + $0 } }

    static func saveToken(_ t: String) { write("token", Data(t.utf8)) }

    static func clearToken() { delete("token") }

    private static let deviceLock = NSLock()
    private static var cachedDeviceID: String?

    /// Random, made once per device (survives reinstalling the patcher while its Keychain stays).
    /// Only generates a new ID when errSecItemNotFound is returned (never overwrites on locked-device errors).
    static var deviceID: String {
        deviceLock.lock()
        defer { deviceLock.unlock() }
        if let cached = cachedDeviceID, !cached.isEmpty { return cached }
        let (data, status) = readWithStatus("device")
        if let data, let d = String(data: data, encoding: .utf8), !d.isEmpty {
            cachedDeviceID = d
            return d
        }
        guard status == errSecItemNotFound else { return "" }
        let d = UUID().uuidString
        if write("device", Data(d.utf8)) == errSecSuccess {
            cachedDeviceID = d
        }
        return d
    }

    static func headers(_ token: String) -> [String: String] {
        ["Authorization": "Bearer \(token)", "X-MeowTok-Device": deviceID]
    }

    private struct Challenge: Decodable { let nonce: String }

    /// Every beta request is signed with this device's Secure Enclave P-256 key over a one-time server nonce:
    /// «<nonce>\n<METHOD>\n<path>». Fails closed instead of downgrading to unsigned bearer auth.
    static func signedHeaders(_ token: String, method: String, url: URL) async throws -> [String: String] {
        if token.hasPrefix("session:") { return ["X-MeowTok-Session": String(token.dropFirst(8))] }
        let devID = deviceID
        guard !devID.isEmpty else { throw BetaError.server("device_id") }
        var h = ["Authorization": "Bearer \(token)", "X-MeowTok-Device": devID]
        guard let key = DeviceKey.publicKey(),
              let challengeURL = URL(string: "\(ReleaseSource.base)/beta/challenge") else {
            throw BetaError.server("device_key")
        }
        var req = URLRequest(url: challengeURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.httpMethod = "GET"
        let (data, resp): (Data, URLResponse)
        do {
            (data, resp) = try await SafeHTTP.data(for: req, maxBytes: 64 * 1024, allowHTTPSRedirects: false)
        } catch {
            throw BetaError.offline(error.localizedDescription)
        }
        guard (resp as? HTTPURLResponse)?.statusCode == 200,
              let c = try? JSONDecoder().decode(Challenge.self, from: data),
              !c.nonce.isEmpty,
              let sig = DeviceKey.sign(Data("\(c.nonce)\n\(method.uppercased())\n\(url.standardized.path)".utf8)) else {
            throw BetaError.server("challenge")
        }
        h["X-MeowTok-Key"] = key.base64EncodedString()
        h["X-MeowTok-Nonce"] = c.nonce
        h["X-MeowTok-Sig"] = sig.base64EncodedString()
        return h
    }

    /// Beta files (mod packages) need the same headers to download — strictly scoped to our HTTPS release origin.
    static func isBetaURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              let baseURL = URL(string: ReleaseSource.base),
              let baseHost = baseURL.host?.lowercased(),
              let host = url.host?.lowercased(),
              host == baseHost,
              (url.port ?? 443) == (baseURL.port ?? 443) else { return false }
        return url.standardized.path.hasPrefix("/beta/")
    }

    private struct Auth: Decodable { let role: BetaRole; let name: String? }
    private struct Tokens: Decodable { let tokens: [BetaToken] }
    struct Created: Decodable, Equatable { let id: String; let name: String; let token: String }
    private struct Failure: Decodable { let error: String }

    static func auth(_ token: String) async throws -> (BetaRole, String?) {
        let a: Auth = try await call("auth", method: "POST", token: token)
        return (a.role, a.name)
    }

    static func releases(_ token: String) async throws -> [GHRelease] {
        try ReleaseFeed.decode(try await raw("releases.json", token: token), updateTikTokIPA: false)
    }

    static func tokens(_ token: String) async throws -> [BetaToken] {
        let t: Tokens = try await call("admin/tokens", token: token)
        return t.tokens
    }

    static func create(name: String, _ token: String) async throws -> Created {
        try await call("admin/tokens", method: "POST", body: ["name": name], token: token)
    }

    static func revoke(id: String, _ token: String) async throws {
        _ = try await raw("admin/revoke", method: "POST", body: ["id": id], token: token)
    }

    /// 1.2.0: what the owner set in «В открытый патчер» — the public version and name, and the changelog
    /// (Russian + translations) composed from the betas he chose. nil fields keep the beta's own.
    struct PromoteEdit: Equatable {
        var version: String?
        var name: String?
        var notes: [String: String]?
    }

    static func promote(tag: String, edit: PromoteEdit? = nil, _ token: String) async throws {
        _ = try await raw("admin/promote", method: "POST", body: body(tag: tag, edit: edit), token: token)
    }

    private static func body(tag: String, edit: PromoteEdit?) -> [String: Any] {
        var body: [String: Any] = ["tag": tag]
        if let v = edit?.version, !v.isEmpty { body["version"] = v }
        if let n = edit?.name, !n.isEmpty { body["name"] = n }
        if let notes = edit?.notes, !notes.isEmpty { body["notes"] = notes }
        return body
    }

    /// 1.2.5 (owner: «откладывать обновления, по таймеру, на дату»): the server promotes the beta itself at `at`.
    struct ScheduleEntry: Decodable, Identifiable, Equatable {
        let id: String
        let tag: String
        let at: String
        var date: Date? { ISO8601DateFormatter().date(from: at) }
    }
    struct ScheduleLogEntry: Decodable, Equatable {
        let at: String
        let tag: String
        let ok: Bool
        let result: String?
    }
    struct Schedule: Decodable { let schedule: [ScheduleEntry]; let log: [ScheduleLogEntry]? }

    static func schedule(tag: String, at: Date, edit: PromoteEdit?, _ token: String) async throws {
        var b = body(tag: tag, edit: edit)
        b["at"] = ISO8601DateFormatter().string(from: at)
        _ = try await raw("admin/schedule", method: "POST", body: b, token: token)
    }

    static func schedule(_ token: String) async throws -> Schedule {
        try await call("admin/schedule", token: token)
    }

    static func cancelSchedule(id: String, _ token: String) async throws {
        _ = try await raw("admin/schedule/cancel", method: "POST", body: ["id": id], token: token)
    }

    /// One line of the deactivation journal (who, when, which version, what).
    struct VersionLogEntry: Decodable, Identifiable, Equatable {
        let at: String
        let by: String?
        let version: String
        let action: String
        var id: String { at + version + action }
    }
    private struct VersionLog: Decodable { let log: [VersionLogEntry] }

    /// 1.2.0: switch a mod version off (`revoked` true) or back on, for everyone, without a new build.
    static func setVersionStatus(_ version: String, revoked: Bool, _ token: String) async throws {
        _ = try await raw("admin/version-status", method: "POST", body: ["version": version, "revoked": revoked], token: token)
    }

    static func versionLog(_ token: String) async throws -> [VersionLogEntry] {
        let l: VersionLog = try await call("admin/version-status/log", token: token)
        return l.log
    }

    private static func call<R: Decodable>(_ path: String, method: String = "GET", body: [String: Any]? = nil,
                                           token: String) async throws -> R {
        try JSONDecoder().decode(R.self, from: try await raw(path, method: method, body: body, token: token))
    }

    private static func raw(_ path: String, method: String = "GET", body: [String: Any]? = nil,
                            token: String) async throws -> Data {
        guard let url = URL(string: "\(ReleaseSource.base)/beta/\(path)") else { throw BetaError.server("url") }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.httpMethod = method
        (try await signedHeaders(token, method: method, url: url)).forEach { req.setValue($1, forHTTPHeaderField: $0) }
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let data: Data
        let resp: URLResponse
        do {
            // Refuse 3xx redirects so X-MeowTok-Session / X-MeowTok-* custom headers can never leak cross-host.
            (data, resp) = try await SafeHTTP.data(for: req, maxBytes: 5 * 1024 * 1024, allowHTTPSRedirects: false)
        } catch {
            throw BetaError.offline(error.localizedDescription)
        }
        let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
        if code == 200 { return data }
        switch (try? JSONDecoder().decode(Failure.self, from: data))?.error {
        case "bad_token": throw BetaError.badToken
        case "revoked": throw BetaError.revoked
        case "other_device": throw BetaError.otherDevice
        case "forbidden": throw BetaError.forbidden
        case "tokens_off": throw BetaError.tokensOff
        case "no_support": throw BetaError.noSupport
        case "verify_required": throw BetaError.verifyRequired
        case "login_required": throw BetaError.loginRequired
        case let e?: throw BetaError.server(e)
        case nil: throw BetaError.server(String(code))
        }
    }

    // MARK: Keychain

    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    private static func readWithStatus(_ account: String) -> (Data?, OSStatus) {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        guard status == errSecSuccess else { return (nil, status) }
        return (out as? Data, status)
    }

    private static func read(_ account: String) -> Data? {
        readWithStatus(account).0
    }

    @discardableResult
    private static func write(_ account: String, _ data: Data) -> OSStatus {
        let q = query(account)
        let attrs: [String: Any] = [kSecValueData as String: data,
                                    kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let s = SecItemUpdate(q as CFDictionary, attrs as CFDictionary)
        if s == errSecItemNotFound {
            var add = q
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            return SecItemAdd(add as CFDictionary, nil)
        }
        return s
    }

    private static func delete(_ account: String) {
        SecItemDelete(query(account) as CFDictionary)
    }
}

/// This device's own P-256 key for the beta channel (1.2.4). Made once, in the Secure Enclave when the phone has one
/// (the private half can never be read out, not even by the patcher); else a key kept in this device's Keychain only.
enum DeviceKey {
    private static let tag = Data("com.m3owmeres.meowpatcher.devicekey".utf8)
    private static let lock = NSLock()
    private static var cached: SecKey?

    private static func load() -> (SecKey?, OSStatus) {
        let q: [String: Any] = [kSecClass as String: kSecClassKey,
                                kSecAttrApplicationTag as String: tag,
                                kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
                                kSecReturnRef as String: true]
        var out: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        guard status == errSecSuccess,
              let ref = out,
              CFGetTypeID(ref) == SecKeyGetTypeID() else { return (nil, status) }
        return ((ref as! SecKey), status)
    }

    private static func make(enclave: Bool) -> SecKey? {
        var acErr: Unmanaged<CFError>?
        defer { acErr?.release() }
        var keyErr: Unmanaged<CFError>?
        defer { keyErr?.release() }
        var priv: [String: Any] = [kSecAttrIsPermanent as String: true, kSecAttrApplicationTag as String: tag]
        var attrs: [String: Any] = [kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
                                    kSecAttrKeySizeInBits as String: 256]
        if enclave {
            guard let ac = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, .privateKeyUsage, &acErr)
            else { return nil }
            priv[kSecAttrAccessControl as String] = ac
            attrs[kSecAttrTokenID as String] = kSecAttrTokenIDSecureEnclave
        } else {
            priv[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        }
        attrs[kSecPrivateKeyAttrs as String] = priv
        return SecKeyCreateRandomKey(attrs as CFDictionary, &keyErr)
    }

    static func privateKey() -> SecKey? {
        lock.lock()
        defer { lock.unlock() }
        if let k = cached { return k }
        let (existing, status) = load()
        if let existing {
            cached = existing
            return existing
        }
        // Only generate a new keypair when none exists (never duplicate on transient/locked Keychain errors).
        guard status == errSecItemNotFound else { return nil }
        let k = make(enclave: true) ?? make(enclave: false)
        cached = k
        return k
    }

    /// The public half, uncompressed (65 bytes: 04 || X || Y).
    static func publicKey() -> Data? {
        guard let priv = privateKey(), let pub = SecKeyCopyPublicKey(priv) else { return nil }
        var err: Unmanaged<CFError>?
        defer { err?.release() }
        return SecKeyCopyExternalRepresentation(pub, &err) as Data?
    }

    /// ECDSA P-256 / SHA-256 over `message`, X9.62 DER.
    static func sign(_ message: Data) -> Data? {
        guard let priv = privateKey() else { return nil }
        var err: Unmanaged<CFError>?
        defer { err?.release() }
        return SecKeyCreateSignature(priv, .ecdsaSignatureMessageX962SHA256, message as CFData, &err) as Data?
    }
}
