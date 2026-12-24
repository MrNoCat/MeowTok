// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import Foundation

/// Where MeowTok builds are published: GitHub Releases for MrNoCat/MeowTok by default.
/// Override via UserDefaults "source.feed" (full releases JSON URL) or "source.base".
enum ReleaseSource {
    static let defaultBase = "https://api.github.com/repos/MrNoCat/MeowTok"

    static var base: String {
        UserDefaults.standard.string(forKey: "source.base")
            .flatMap { raw -> String? in
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                guard trimmed.hasPrefix("https://"), URL(string: trimmed)?.host != nil else { return nil }
                return trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
            } ?? defaultBase
    }

    static var slug: String { URL(string: base)?.host ?? base }

    static var isGitHubHost: Bool {
        URL(string: base)?.host?.lowercased() == "api.github.com"
    }

    static var feedURL: URL {
        if let custom = UserDefaults.standard.string(forKey: "source.feed")?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           custom.hasPrefix("https://"),
           let u = URL(string: custom), u.host != nil {
            return u
        }
        if isGitHubHost {
            if let u = URL(string: "\(base)/releases?per_page=50") { return u }
        } else if let u = URL(string: "\(base)/releases.json") {
            return u
        }
        return URL(string: "\(defaultBase)/releases?per_page=50")!
    }

    /// Trusted HTTPS manifest endpoint for on-device itms-services install; points iOS installd to LocalServer on 127.0.0.1.
    static let defaultManifestBase = "https://meowtok-sponsorblock.egorillarionov69.workers.dev"

    static func manifestURL(bundleID: String, title: String, version: String) -> URL {
        let hostBase = isGitHubHost ? defaultManifestBase : base
        let fallback = URL(string: "\(defaultManifestBase)/install/manifest.plist")!
        guard var c = URLComponents(string: "\(hostBase)/install/manifest.plist")
                ?? URLComponents(string: "\(defaultManifestBase)/install/manifest.plist") else {
            return fallback
        }
        c.queryItems = [URLQueryItem(name: "bundle", value: bundleID),
                        URLQueryItem(name: "title", value: title),
                        URLQueryItem(name: "version", value: version)]
        return c.url ?? fallback
    }
}

struct GHAsset: Decodable, Hashable {
    let id: Int
    let name: String
    let size: Int64
    let browserDownloadUrl: URL
    /// "sha256:<hex>", filled by GitHub for assets uploaded since mid-2025.
    let digest: String?
}

struct GHRelease: Decodable, Identifiable, Hashable {
    let id: Int
    let tagName: String
    let name: String?
    let body: String?
    let draft: Bool
    let prerelease: Bool
    let publishedAt: Date?
    let htmlUrl: URL
    let assets: [GHAsset]
    let promoted: Bool?
    let displayVersion: String?
    let updateName: String?
    let modVersion: String?
    let modBuild: Int?
    let notesI18n: [String: String]?

    /// The mod package (dylib + ElleKit + resources) the patcher injects into the user's TikTok.
    var modPackage: GHAsset? {
        assets.first {
            let n = $0.name.lowercased()
            return (n.hasPrefix("meowtok-mod") || n.hasPrefix("meowtok")) && n.hasSuffix(".zip")
        }
    }

    /// Optional TikTok IPA if hosted in the release (TikTok-<ver>.ipa, TikTok_<ver>.ipa, or TikTok.ipa).
    var tiktokIPA: GHAsset? {
        assets.first {
            let n = $0.name.lowercased()
            return (n.hasPrefix("tiktok-") || n.hasPrefix("tiktok_") || n == "tiktok.ipa") && n.hasSuffix(".ipa")
        }
    }

    /// A newer build of MeowPatcher, if the release carries one.
    var patcherIPA: GHAsset? {
        assets.first { $0.name.lowercased().hasPrefix("meowpatcher") && $0.name.lowercased().hasSuffix(".ipa") }
    }

    var version: String { tagName.hasPrefix("v") ? String(tagName.dropFirst()) : tagName }

    var baseVersion: String { version.split(separator: "-").first.map(String.init) ?? version }

    var title: String {
        if let name, !name.isEmpty { return name }
        return "MeowTok \(version)"
    }

    private func field(_ key: String) -> String? {
        guard let body else { return nil }
        for raw in body.split(whereSeparator: \.isNewline) {
            let line = raw.replacingOccurrences(of: "`", with: "").trimmingCharacters(in: .whitespaces)
            guard line.lowercased().hasPrefix(key.lowercased()) else { continue }
            return line.dropFirst(key.count).trimmingCharacters(in: CharacterSet(charactersIn: ": ").union(.whitespaces))
        }
        return nil
    }

    func expectedSHA256(of asset: GHAsset) -> String? {
        if let d = asset.digest, d.hasPrefix("sha256:") {
            let hex = String(d.dropFirst(7)).lowercased()
            if hex.count == 64 && hex.allSatisfy(\.isHexDigit) { return hex }
        }
        guard let hex = field("sha256 \(asset.name)")?.lowercased(), hex.count == 64, hex.allSatisfy(\.isHexDigit)
        else { return nil }
        return hex
    }

    private static func isValidVersionToken(_ s: String) -> Bool {
        s.range(of: #"^\d+(\.\d+){1,3}(-[A-Za-z0-9.]+)?$"#, options: .regularExpression) != nil
    }

    var patcherVersion: String? {
        if let f = field("patcher:"), !f.isEmpty, Self.isValidVersionToken(f) { return f }
        guard let name = patcherIPA?.name else { return nil }
        let re = try? NSRegularExpression(pattern: "(\\d+\\.\\d+(?:\\.\\d+)?)")
        let m = re?.firstMatch(in: name, range: NSRange(name.startIndex..., in: name))
        return m.flatMap { Range($0.range(at: 1), in: name) }.map { String(name[$0]) }
    }
    var tiktokVersion: String? {
        guard let f = field("tiktok:"), !f.isEmpty else { return nil }
        return f
    }

    var statusVersion: String { displayVersion.flatMap { $0.isEmpty ? nil : $0 } ?? baseVersion }

    var localizedNotes: String {
        let lang = L10n.language
        guard lang != .ru, let t = notesI18n else { return notes }
        let pick = t[lang.rawValue].flatMap { $0.isEmpty ? nil : $0 } ?? t["en"].flatMap { $0.isEmpty ? nil : $0 }
        return pick?.trimmingCharacters(in: .whitespacesAndNewlines) ?? notes
    }

    var notes: String {
        (body ?? "")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter {
                let l = $0.lowercased().replacingOccurrences(of: "`", with: "").trimmingCharacters(in: .whitespaces)
                return !(l.hasPrefix("sha256 ") || l.hasPrefix("patcher:") || l.hasPrefix("tiktok:"))
            }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct VersionStatus: Decodable, Equatable {
    struct Entry: Decodable, Equatable { let at: String?; let by: String? }
    let revoked: [String: Entry]
    let updated: String?

    static let empty = VersionStatus(revoked: [:], updated: nil)

    static func fetch() async throws -> VersionStatus {
        guard !ReleaseSource.isGitHubHost,
              let url = URL(string: "\(ReleaseSource.base)/versions/status.json") else { return .empty }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.httpMethod = "GET"
        let (data, resp) = try await SafeHTTP.data(for: req, maxBytes: 2 * 1024 * 1024, allowHTTPSRedirects: true)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return .empty }
        return try JSONDecoder().decode(VersionStatus.self, from: data)
    }
}

enum FeedError: LocalizedError {
    case notFound, rateLimited(Date?), http(Int), offline(String)

    var errorDescription: String? {
        switch self {
        case .notFound:
            return T("Сервер обновлений %@ пока пуст или недоступен.", ReleaseSource.slug)
        case .rateLimited(let reset):
            if let reset {
                return T("Сервер ограничил запросы. Попробуй после %@.",
                         DateFormatter.localizedString(from: reset, dateStyle: .none, timeStyle: .short))
            }
            return T("Сервер ограничил запросы. Попробуй через час.")
        case .http(let code):
            return T("Сервер обновлений ответил ошибкой %@.", String(code))
        case .offline(let why):
            return T("Нет связи с сервером обновлений: %@", why)
        }
    }
}

enum ReleaseFeed {
    private static let ipaLock = NSLock()
    private static var _latestTikTokIPA: GHAsset?
    /// Most recent TikTok*.ipa found across ALL published releases (including a dedicated TikTok-only release).
    static var latestTikTokIPA: GHAsset? {
        get { ipaLock.lock(); defer { ipaLock.unlock() }; return _latestTikTokIPA }
        set { ipaLock.lock(); defer { ipaLock.unlock() }; _latestTikTokIPA = newValue }
    }

    static func fetch() async throws -> [GHRelease] {
        var req = URLRequest(url: ReleaseSource.feedURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.setValue("MeowPatcher/1.0", forHTTPHeaderField: "User-Agent")
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let data: Data
        let resp: URLResponse
        do {
            (data, resp) = try await SafeHTTP.data(for: req, maxBytes: 5 * 1024 * 1024, allowHTTPSRedirects: true)
        } catch {
            throw FeedError.offline(error.localizedDescription)
        }
        guard let http = resp as? HTTPURLResponse else { throw FeedError.http(-1) }
        switch http.statusCode {
        case 200: break
        case 404: throw FeedError.notFound
        case 403, 429:
            let reset = http.value(forHTTPHeaderField: "X-RateLimit-Reset").flatMap(TimeInterval.init)
                .map { Date(timeIntervalSince1970: $0) }
            throw FeedError.rateLimited(reset)
        default: throw FeedError.http(http.statusCode)
        }
        var decoded = try decode(data)
        // GitHub's /releases list can occasionally lag behind /releases/latest; merge latest if missing.
        if ReleaseSource.isGitHubHost,
           let latestURL = URL(string: "\(ReleaseSource.base)/releases/latest") {
            var lreq = URLRequest(url: latestURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
            lreq.setValue("MeowPatcher/1.0", forHTTPHeaderField: "User-Agent")
            lreq.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            if let (ldata, lresp) = try? await SafeHTTP.data(for: lreq, maxBytes: 2 * 1024 * 1024, allowHTTPSRedirects: true),
               (lresp as? HTTPURLResponse)?.statusCode == 200 {
                let dec = JSONDecoder()
                dec.keyDecodingStrategy = .convertFromSnakeCase
                dec.dateDecodingStrategy = .iso8601
                if let latest = try? dec.decode(GHRelease.self, from: ldata),
                   !latest.draft,
                   !decoded.contains(where: { $0.id == latest.id || $0.tagName == latest.tagName }) {
                    if let ipa = latest.tiktokIPA { latestTikTokIPA = ipa }
                    if latest.modPackage != nil {
                        decoded.insert(latest, at: 0)
                    }
                }
            }
        }
        return decoded
    }

    static func decode(_ data: Data, updateTikTokIPA: Bool = true) throws -> [GHRelease] {
        let dec = JSONDecoder()
        dec.keyDecodingStrategy = .convertFromSnakeCase
        dec.dateDecodingStrategy = .iso8601
        let all = try dec.decode([GHRelease].self, from: data)
            .filter { !$0.draft }
            .sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }
        if updateTikTokIPA, let found = all.compactMap(\.tiktokIPA).first {
            latestTikTokIPA = found
        }
        return all.filter { $0.modPackage != nil }
    }
}

enum VersionOrder {
    static func isNewer(_ a: String, than b: String) -> Bool {
        let aParts = a.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let bParts = b.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let pa = (aParts.first ?? "").split(separator: ".")
        let pb = (bParts.first ?? "").split(separator: ".")
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? String(pa[i]) : "0"
            let y = i < pb.count ? String(pb[i]) : "0"
            if let nx = Int(x), let ny = Int(y) {
                if nx != ny { return nx > ny }
            } else if x != y {
                return x > y
            }
        }
        // Same base version: release (no prerelease suffix) is newer than prerelease (e.g. 2.0.0 > 2.0.0-beta.1).
        let aPre = aParts.count > 1 ? String(aParts[1]) : ""
        let bPre = bParts.count > 1 ? String(bParts[1]) : ""
        if aPre.isEmpty != bPre.isEmpty { return aPre.isEmpty }
        let sa = aPre.split(separator: ".")
        let sb = bPre.split(separator: ".")
        for i in 0..<max(sa.count, sb.count) {
            if i >= sa.count { return false }
            if i >= sb.count { return true }
            let x = String(sa[i]), y = String(sb[i])
            if let nx = Int(x), let ny = Int(y) {
                if nx != ny { return nx > ny }
            } else if x != y {
                return x > y
            }
        }
        return false
    }
}
