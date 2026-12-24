// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import CryptoKit
import Foundation
import SwiftUI
import UIKit

// 1.3.0 (owner 24.11): an account in MeowPatcher is the TikTok account MeowTok is logged in with. The patcher opens
// meowtok://patcher-login?code=…, the mod asks «Войти в MeowPatcher как @handle?» and sends the profile to the server,
// then opens meowpatcher://login?code=… and the patcher takes the session (server/vps/accounts.mjs).

struct BadgeInfo: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let symbol: String
    let c: [String]
    let img: String?
}

struct UserStyle: Codable, Equatable {
    let nick: [String]?
    let badges: [BadgeInfo]
}

struct TelegramLink: Codable, Equatable {
    let username: String?
    let name: String?
}

/// A profile as others see it (reviews, the author of a product).
struct PublicUser: Codable, Equatable, Identifiable {
    let uid: String
    let handle: String
    let nick: String
    let avatar: String?
    let style: UserStyle?
    let tg: String?
    var id: String { uid }
}

/// The signed-in user's own profile.
struct AccountUser: Codable, Equatable {
    let uid: String
    let handle: String
    let nick: String
    let avatar: String?
    let style: UserStyle?
    let tg: TelegramLink?
    let hideTg: Bool

    var asPublic: PublicUser {
        PublicUser(uid: uid, handle: handle, nick: nick, avatar: avatar, style: style, tg: hideTg ? nil : tg?.username)
    }
}

struct Rating: Codable, Equatable {
    let avg: Double
    let count: Int
    let dist: [Int]
    static let empty = Rating(avg: 0, count: 0, dist: [0, 0, 0, 0, 0])
}

struct Review: Codable, Equatable, Identifiable {
    let uid: String
    let stars: Int
    let text: String
    let at: String
    let edited: String?
    let user: PublicUser
    var id: String { uid }

    var date: Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: edited ?? at)
    }
}

struct ReviewsPage: Codable, Equatable {
    let summary: Rating
    let items: [Review]
}

struct Product: Codable, Equatable, Identifiable {
    struct Author: Codable, Equatable { let name: String; let uid: String? }
    let id: String
    let name: String
    let kind: String
    let icon: String?
    let author: Author
    let telegram: String?
    let source: String?
    let description: [String: String]
    var verified: Bool? = nil
    var rating: Rating?

    var localizedDescription: String {
        description[L10n.language.rawValue] ?? description["ru"] ?? description.values.first ?? ""
    }

    /// Shown before the catalog comes from the server, and when it can't be reached.
    static let meowtok = Product(
        id: "meowtok", name: "MeowTok", kind: "meowtok", icon: nil,
        author: Author(name: "m3owmeres", uid: nil),
        telegram: nil, source: "https://github.com/MrNoCat/MeowTok",
        description: ["ru": "Мод TikTok для iPhone от m3owmeres: пропуск рекламы, скачивание видео и фото без водяного знака, режим-призрак, пароль на приложение и чаты, папки чатов, кастомный дизайн.",
                      "en": "A TikTok mod for iPhone by m3owmeres: ad skip, watermark-free video & photo downloads, ghost mode, app & chat passcode, chat folders, custom design.",
                      "uk": "Мод TikTok для iPhone від m3owmeres: пропуск реклами, завантаження відео й фото без водяного знаку, режим-привид, пароль на застосунок і чати, папки чатів, власний дизайн.",
                      "be": "Мод TikTok для iPhone ад m3owmeres: пропуск рэкламы, спампоўка відэа і фота без вадзянога знака, рэжым-прывід, пароль на праграму і чаты, папкі чатаў, свой дызайн."],
        verified: true, rating: nil)
}

enum AccountError: LocalizedError {
    case server(String), loginRequired, noMeowTok, expired, cancelled

    var errorDescription: String? {
        switch self {
        case .server(let s): return T("Ошибка сервера: %@", s)
        case .loginRequired: return T("Войди в аккаунт ещё раз.")
        case .noMeowTok: return T("MeowTok не открылся. Установи MeowTok 2.1.21 или новее и попробуй снова.")
        case .expired: return T("Вход не подтвердили вовремя. Попробуй ещё раз.")
        case .cancelled: return T("Вход отменён в MeowTok.")
        }
    }
}

enum AccountAPI {
    private static let service = "com.m3owmeres.meowpatcher.account"
    static var base: String { ReleaseSource.base }

    static var session: String? { Keychain.read(service, "session").map { String(decoding: $0, as: UTF8.self) } }
    static func saveSession(_ s: String) { Keychain.write(service, "session", Data(s.utf8)) }
    static func clearSession() { Keychain.delete(service, "session") }

    static func url(_ path: String) throws -> URL {
        guard let u = URL(string: base + path) else { throw AccountError.server("url") }
        return u
    }
    static func absolute(_ path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        if path.hasPrefix("https://") { return URL(string: path) }
        return path.hasPrefix("/") ? URL(string: base + path) : nil
    }

    static func isSafeID(_ raw: String) -> Bool {
        guard !raw.isEmpty, raw.count <= 64 else { return false }
        return raw.unicodeScalars.allSatisfy {
            ($0.value >= 48 && $0.value <= 57) ||
            ($0.value >= 65 && $0.value <= 90) ||
            ($0.value >= 97 && $0.value <= 122) ||
            $0.value == 45 || $0.value == 95
        }
    }

    @discardableResult
    static func call(_ method: String, _ path: String, body: [String: Any]? = nil,
                     auth: Bool = false, bearerOverride: String? = nil,
                     allowedStatuses: Set<Int> = []) async throws -> (Data, Int) {
        var req = URLRequest(url: try url(path), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.httpMethod = method
        if let body {
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            req.setValue("application/json", forHTTPHeaderField: "content-type")
        }
        if let tok = bearerOverride {
            req.setValue("Bearer \(tok)", forHTTPHeaderField: "authorization")
        } else if auth {
            guard let s = session else { throw AccountError.loginRequired }
            req.setValue("Bearer \(s)", forHTTPHeaderField: "authorization")
        }
        // Refuse 3xx redirects on account API calls so bearer tokens can never leak to third-party hosts.
        let (data, resp) = try await SafeHTTP.data(for: req, maxBytes: 2 * 1024 * 1024, allowHTTPSRedirects: false)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 && auth { throw AccountError.loginRequired }
        if !((200...299).contains(code) || allowedStatuses.contains(code)) {
            let e = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw AccountError.server(e ?? String(code))
        }
        return (data, code)
    }

    static func decode<T: Decodable>(_ t: T.Type, _ data: Data) throws -> T { try JSONDecoder().decode(t, from: data) }

    static var isGitHubOnly: Bool { ReleaseSource.isGitHubHost }

    static func products() async throws -> [Product] {
        if isGitHubOnly { return [.meowtok] }
        let (d, _) = try await call("GET", "/products.json")
        return try decode([Product].self, d)
    }

    static func reviews(_ product: String) async throws -> ReviewsPage {
        if isGitHubOnly { return ReviewsPage(summary: .empty, items: []) }
        guard isSafeID(product) else { throw AccountError.server("product") }
        let (d, _) = try await call("GET", "/reviews/\(product).json")
        return try decode(ReviewsPage.self, d)
    }

    static func user(_ uid: String) async throws -> PublicUser? {
        if isGitHubOnly { return nil }
        guard isSafeID(uid) else { return nil }
        let (d, code) = try await call("GET", "/u/\(uid).json", allowedStatuses: [404])
        return code == 200 ? try decode(PublicUser.self, d) : nil
    }
}

/// Generic-password items of this device only (not in backups, not on other devices).
enum Keychain {
    private static func query(_ service: String, _ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }
    static func read(_ service: String, _ account: String) -> Data? {
        var q = query(service, account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }
    @discardableResult
    static func write(_ service: String, _ account: String, _ data: Data) -> OSStatus {
        let q = query(service, account)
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
    static func delete(_ service: String, _ account: String) { SecItemDelete(query(service, account) as CFDictionary) }
}

@MainActor
final class AccountStore: ObservableObject {
    @Published var user: AccountUser?
    @Published var isOwner = false
    @Published var loggingIn = false
    @Published var error: String?
    @Published var products: [Product] = [.meowtok]
    @Published var reviews: [String: ReviewsPage] = [:]
    @Published var linkingTelegram = false
    /// Signed in, signed out or the profile changed: PatcherModel checks the beta again (it goes by the account's badge).
    var onAccountChange: (() async -> Void)?
    /// 1.3.4: the account was verified in MeowTok when it signed in (the beta needs that).
    @Published var verified = UserDefaults.standard.bool(forKey: "account.verified")

    private var pending: (code: String, secret: String)?
    private var pollTask: Task<Void, Never>?
    private var loginGen: Int = 0
    private var people: [String: PublicUser] = [:]

    init() {
        if let d = UserDefaults.standard.data(forKey: "account.user") { user = try? JSONDecoder().decode(AccountUser.self, from: d) }
        isOwner = UserDefaults.standard.bool(forKey: "account.owner")
        if AccountAPI.session == nil {
            store(nil, owner: false)
            setVerified(false)
        }
    }

    var loggedIn: Bool { user != nil }

    private func store(_ u: AccountUser?, owner: Bool) {
        user = u
        isOwner = owner
        UserDefaults.standard.set(u.flatMap { try? JSONEncoder().encode($0) }, forKey: "account.user")
        UserDefaults.standard.set(owner, forKey: "account.owner")
    }

    // MARK: Catalog and reviews

    func loadProducts() async {
        if let list = try? await AccountAPI.products(), !list.isEmpty { products = list }
    }

    func loadReviews(_ product: String) async {
        if let page = try? await AccountAPI.reviews(product) {
            reviews[product] = page
            if let i = products.firstIndex(where: { $0.id == product }) { products[i].rating = page.summary }
        }
    }

    func myReview(_ product: String) -> Review? {
        guard let uid = user?.uid else { return nil }
        return reviews[product]?.items.first { $0.uid == uid }
    }

    func sendReview(_ product: String, stars: Int, text: String) async -> Bool {
        guard AccountAPI.isSafeID(product) else { return false }
        do {
            try await AccountAPI.call("POST", "/reviews/\(product)", body: ["stars": stars, "text": text], auth: true)
            Haptics.success()
            await loadReviews(product)
            return true
        } catch { fail(error); return false }
    }

    func deleteReview(_ product: String, uid: String? = nil) async {
        guard AccountAPI.isSafeID(product) else { return }
        if let uid, !AccountAPI.isSafeID(uid) { return }
        let q = uid.map { "?uid=\($0)" } ?? ""
        do {
            try await AccountAPI.call("DELETE", "/reviews/\(product)\(q)", auth: true)
            await loadReviews(product)
        } catch { fail(error) }
    }

    func person(_ uid: String) async -> PublicUser? {
        if let p = people[uid] { return p }
        let p = try? await AccountAPI.user(uid)
        if let p { people[uid] = p }
        return p ?? nil
    }

    // MARK: Login

    func login() async {
        guard !loggingIn else { return }
        guard !AccountAPI.isGitHubOnly else {
            fail(AccountError.server("unavailable"))
            return
        }
        error = nil
        loggingIn = true
        loginGen &+= 1
        let gen = loginGen
        let secret = Data((0..<32).map { _ in UInt8.random(in: 0...255) }).map { String(format: "%02x", $0) }.joined()
        let h = SHA256.hash(data: Data(secret.utf8)).map { String(format: "%02x", $0) }.joined()
        do {
            let (d, _) = try await AccountAPI.call("POST", "/account/login/start", body: ["h": h])
            guard gen == loginGen else { return }
            guard let code = (try JSONSerialization.jsonObject(with: d) as? [String: Any])?["code"] as? String,
                  AccountAPI.isSafeID(code) else { throw AccountError.server("code") }
            var comps = URLComponents()
            comps.scheme = "meowtok"
            comps.host = "patcher-login"
            comps.queryItems = [URLQueryItem(name: "code", value: code)]
            guard let url = comps.url else { throw AccountError.server("code") }
            pending = (code, secret)
            let opened = await UIApplication.shared.open(url)
            guard gen == loginGen else { return }
            if !opened { pending = nil; throw AccountError.noMeowTok }
            poll()
        } catch {
            guard gen == loginGen else { return }
            pending = nil
            loggingIn = false
            fail(error)
        }
    }

    func cancelLogin() {
        loginGen &+= 1
        pollTask?.cancel()
        pollTask = nil
        if let p = pending { Task { try? await AccountAPI.call("POST", "/account/login/cancel", body: ["code": p.code]) } }
        pending = nil
        loggingIn = false
    }

    /// meowpatcher://login?code=… (the mod sends the user back), meowpatcher://account (back from Telegram).
    func handle(_ url: URL) -> Bool {
        guard url.scheme == "meowpatcher" else { return false }
        switch url.host {
        case "login":
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            if items.contains(where: { $0.name == "cancel" }) {
                cancelLogin()
                error = AccountError.cancelled.localizedDescription
            } else if pending != nil {
                Task { await claim() }
            }
            return true
        case "account", "tg-linked":
            linkingTelegram = false
            Task { await refresh() }
            return true
        default:
            return false
        }
    }

    /// Called when the patcher comes back to the screen: the user may return by hand, without the mod's link.
    func resumed() {
        if pending != nil { Task { await claim() } }
        if linkingTelegram { linkingTelegram = false; Task { await refresh() } }
        // 1.3.3: back from MeowTok after changing the nick colour or gradient there: show it here too.
        else if user != nil, Date().timeIntervalSince(lastRefresh) > 15 { Task { await refresh() } }
    }

    private var lastRefresh = Date.distantPast

    private func poll() {
        pollTask?.cancel()
        pollTask = Task {
            for _ in 0..<24 {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if Task.isCancelled || pending == nil { return }
                if UIApplication.shared.applicationState == .active { await claim() }
            }
            if pending != nil { pending = nil; loggingIn = false; error = AccountError.expired.localizedDescription }
        }
    }

    private var claiming = false
    private func claim() async {
        guard let p = pending, !claiming else { return }
        let gen = loginGen
        claiming = true
        defer { claiming = false }
        do {
            let (d, code) = try await AccountAPI.call("POST", "/account/login/claim",
                                                      body: ["code": p.code, "secret": p.secret],
                                                      allowedStatuses: [202, 410])
            guard gen == loginGen, pending?.code == p.code else { return }
            if code == 202 { return }
            pending = nil
            pollTask?.cancel()
            pollTask = nil
            loggingIn = false
            if code == 410 {
                let e = (try? JSONSerialization.jsonObject(with: d) as? [String: Any])?["error"] as? String
                error = (e == "cancelled" ? AccountError.cancelled : AccountError.expired).localizedDescription
                return
            }
            struct Claim: Decodable { let session: String; let user: AccountUser; let owner: Bool; let verified: Bool? }
            let c = try AccountAPI.decode(Claim.self, d)
            AccountAPI.saveSession(c.session)
            withAnimation(.spring()) { store(c.user, owner: c.owner) }
            setVerified(c.verified ?? false)
            Haptics.success()
            await onAccountChange?()
        } catch is URLError {
            // Transient network error while resuming from MeowTok — keep pending so poll() retries.
            return
        } catch {
            guard gen == loginGen else { return }
            pending = nil
            pollTask?.cancel()
            pollTask = nil
            loggingIn = false
            fail(error)
        }
    }

    func refresh() async {
        guard !AccountAPI.isGitHubOnly, let sess = AccountAPI.session else { return }
        lastRefresh = Date()
        do {
            struct Me: Decodable { let user: AccountUser; let owner: Bool; let verified: Bool? }
            let (d, _) = try await AccountAPI.call("GET", "/account/me", auth: true)
            guard AccountAPI.session == sess else { return }
            let me = try AccountAPI.decode(Me.self, d)
            withAnimation(.spring()) { store(me.user, owner: me.owner) }
            setVerified(me.verified ?? false)
        } catch AccountError.loginRequired {
            guard AccountAPI.session == sess else { return }
            AccountAPI.clearSession()
            withAnimation(.spring()) { store(nil, owner: false) }
            setVerified(false)
            await onAccountChange?()
        } catch {}
    }

    func logout() {
        loginGen &+= 1
        pollTask?.cancel()
        pollTask = nil
        pending = nil
        loggingIn = false
        linkingTelegram = false
        let oldSession = AccountAPI.session
        // Clear local Keychain session synchronously so offline/force-quit logout never leaves live credentials behind.
        AccountAPI.clearSession()
        withAnimation(.spring()) { store(nil, owner: false) }
        setVerified(false)
        Task {
            if let oldSession {
                try? await AccountAPI.call("POST", "/account/logout", auth: false, bearerOverride: oldSession)
            }
            await onAccountChange?()
        }
    }

    private func setVerified(_ v: Bool) {
        verified = v
        UserDefaults.standard.set(v, forKey: "account.verified")
    }

    // MARK: Telegram

    func linkTelegram() async {
        do {
            let (d, _) = try await AccountAPI.call("POST", "/account/tg/start", auth: true)
            guard let s = (try JSONSerialization.jsonObject(with: d) as? [String: Any])?["url"] as? String,
                  let url = URL(string: s),
                  let scheme = url.scheme?.lowercased(),
                  (scheme == "tg" || (scheme == "https" && url.host?.lowercased() == "t.me")) else {
                throw AccountError.server("url")
            }
            let opened = await UIApplication.shared.open(url)
            if opened {
                linkingTelegram = true
            } else {
                throw AccountError.server("open")
            }
        } catch { fail(error) }
    }

    func unlinkTelegram() async {
        do {
            try await AccountAPI.call("DELETE", "/account/tg", auth: true)
            await refresh()
        } catch { fail(error) }
    }

    func setHideTelegram(_ hide: Bool) async {
        do {
            try await AccountAPI.call("POST", "/account/settings", body: ["hideTg": hide], auth: true)
            await refresh()
        } catch { fail(error) }
    }

    private func fail(_ e: Error) {
        if case AccountError.loginRequired = e {
            AccountAPI.clearSession()
            withAnimation(.spring()) { store(nil, owner: false) }
            setVerified(false)
            Task { await onAccountChange?() }
        }
        error = e.localizedDescription
        Haptics.error()
    }
}
