// MeowPatcher — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
import Foundation

struct MeowRemoteAsset: Equatable {
    let name: String
    let url: URL
    let size: Int64
}

struct MeowRelease: Identifiable, Equatable {
    let id: String
    let tag: String
    let name: String
    let notes: String
    let tiktokVersion: String?
    let modZipURL: URL?
    let modZipName: String?
    let modZipSize: Int64
    let tiktokIPA: MeowRemoteAsset?
    let publishedAt: String
}

final class MeowReleaseService: NSObject, ObservableObject, URLSessionDownloadDelegate {
    static let shared = MeowReleaseService()

    @Published var releases: [MeowRelease] = []
    @Published var selectedRelease: MeowRelease?
    @Published var remoteTikTokIPAs: [MeowRemoteAsset] = []
    @Published var isLoading = false
    @Published var downloadProgress: Double = 0
    @Published var isDownloading = false
    @Published var errorMessage: String?

    private var downloadContinuation: CheckedContinuation<URL, Error>?
    private var downloadTargetURL: URL?
    private var progressHandler: ((Double) -> Void)?
    private lazy var session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 25
        cfg.timeoutIntervalForResource = 600
        return URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }()

    var cacheDir: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("MeowModCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    var activeTikTokVersion: String {
        if let v = selectedRelease?.tiktokVersion, !v.isEmpty { return v }
        if let name = bestRemoteTikTokIPA?.name {
            let digits = name.replacingOccurrences(of: ".ipa", with: "", options: .caseInsensitive)
                .replacingOccurrences(of: "TikTok_", with: "", options: .caseInsensitive)
                .replacingOccurrences(of: "TikTok-", with: "", options: .caseInsensitive)
            if !digits.isEmpty && digits.first?.isNumber == true { return digits }
        }
        return "48.0.0"
    }

    /// Best matching decrypted TikTok .ipa hosted in GitHub Releases (prefers one matching the selected mod's tiktok version).
    var bestRemoteTikTokIPA: MeowRemoteAsset? {
        if let direct = selectedRelease?.tiktokIPA { return direct }
        if let want = selectedRelease?.tiktokVersion, !want.isEmpty,
           let matched = remoteTikTokIPAs.first(where: { $0.name.contains(want) }) {
            return matched
        }
        return remoteTikTokIPAs.first
    }

    func cachedURL(forFileName name: String?) -> URL? {
        guard let name = name, !name.isEmpty else { return nil }
        let u = cacheDir.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    func cachedModURL(for release: MeowRelease) -> URL? {
        cachedURL(forFileName: release.modZipName)
    }

    func cachedTikTokIPAURL() -> URL? {
        cachedURL(forFileName: bestRemoteTikTokIPA?.name)
    }

    private static func parseTikTokVersion(from body: String) -> String? {
        for rawLine in body.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.lowercased().hasPrefix("tiktok:") {
                let val = line.dropFirst(7).trimmingCharacters(in: .whitespaces)
                if !val.isEmpty { return val }
            }
        }
        return nil
    }

    private static func isTikTokIPAAsset(_ lowerName: String) -> Bool {
        guard lowerName.hasSuffix(".ipa") else { return false }
        return lowerName.hasPrefix("tiktok-") || lowerName.hasPrefix("tiktok_") || lowerName == "tiktok.ipa"
    }

    @MainActor
    func fetchReleases() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        guard let url = URL(string: "https://api.github.com/repos/MrNoCat/MeowTok/releases?per_page=50") else { return }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("MeowPatcher/2.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, http.statusCode != 200 {
                throw NSError(domain: "MeowRelease", code: http.statusCode,
                              userInfo: [NSLocalizedDescriptionKey: "GitHub API HTTP \(http.statusCode)"])
            }
            guard let arr = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                throw NSError(domain: "MeowRelease", code: -1,
                              userInfo: [NSLocalizedDescriptionKey: "Invalid releases JSON"])
            }
            var parsed: [MeowRelease] = []
            var allTikTokIPAs: [MeowRemoteAsset] = []
            for item in arr {
                let tag = item["tag_name"] as? String ?? ""
                let name = item["name"] as? String ?? tag
                let body = item["body"] as? String ?? ""
                let pub = item["published_at"] as? String ?? ""
                let ttVer = Self.parseTikTokVersion(from: body)
                let assets = item["assets"] as? [[String: Any]] ?? []
                var zipURL: URL?
                var zipName: String?
                var zipSize: Int64 = 0
                var ttAsset: MeowRemoteAsset?
                for a in assets {
                    let aname = a["name"] as? String ?? ""
                    let lower = aname.lowercased()
                    guard let dl = a["browser_download_url"] as? String, let u = URL(string: dl) else { continue }
                    let sz = (a["size"] as? NSNumber)?.int64Value ?? 0
                    if lower.hasPrefix("meowtok-mod") && lower.hasSuffix(".zip") && zipURL == nil {
                        zipURL = u
                        zipName = aname
                        zipSize = sz
                    } else if Self.isTikTokIPAAsset(lower) {
                        let remote = MeowRemoteAsset(name: aname, url: u, size: sz)
                        if ttAsset == nil { ttAsset = remote }
                        if !allTikTokIPAs.contains(where: { $0.name == aname }) {
                            allTikTokIPAs.append(remote)
                        }
                    }
                }
                if zipURL != nil {
                    parsed.append(MeowRelease(
                        id: tag,
                        tag: tag,
                        name: name,
                        notes: body,
                        tiktokVersion: ttVer,
                        modZipURL: zipURL,
                        modZipName: zipName,
                        modZipSize: zipSize,
                        tiktokIPA: ttAsset,
                        publishedAt: pub
                    ))
                }
            }
            self.remoteTikTokIPAs = allTikTokIPAs
            self.releases = parsed
            if self.selectedRelease == nil || !parsed.contains(where: { $0.id == self.selectedRelease?.id }) {
                self.selectedRelease = parsed.first
            }
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }

    func downloadAsset(remoteURL: URL, fileName: String, onProgress: ((Double) -> Void)? = nil) async throws -> URL {
        if let existing = cachedURL(forFileName: fileName) {
            return existing
        }
        let target = cacheDir.appendingPathComponent(fileName)
        await MainActor.run {
            self.isDownloading = true
            self.downloadProgress = 0
        }
        defer {
            Task { @MainActor in
                self.isDownloading = false
            }
        }
        return try await withCheckedThrowingContinuation { cont in
            self.downloadTargetURL = target
            self.downloadContinuation = cont
            self.progressHandler = onProgress
            var req = URLRequest(url: remoteURL)
            req.setValue("MeowPatcher/2.0", forHTTPHeaderField: "User-Agent")
            self.session.downloadTask(with: req).resume()
        }
    }

    func ensureModDownloaded(for release: MeowRelease, onProgress: ((Double) -> Void)? = nil) async throws -> URL {
        guard let remote = release.modZipURL, let name = release.modZipName else {
            throw NSError(domain: "MeowRelease", code: -2,
                          userInfo: [NSLocalizedDescriptionKey: "Release has no meowtok-mod.zip asset"])
        }
        return try await downloadAsset(remoteURL: remote, fileName: name, onProgress: onProgress)
    }

    func ensureTikTokIPADownloaded(onProgress: ((Double) -> Void)? = nil) async throws -> URL {
        guard let asset = bestRemoteTikTokIPA else {
            throw NSError(domain: "MeowRelease", code: -3,
                          userInfo: [NSLocalizedDescriptionKey: "No TikTok .ipa found in GitHub Releases"])
        }
        return try await downloadAsset(remoteURL: asset.url, fileName: asset.name, onProgress: onProgress)
    }

    func clearCache() {
        try? FileManager.default.removeItem(at: cacheDir)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    // MARK: - URLSessionDownloadDelegate

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let pct = min(max(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite), 0), 1)
        let handler = self.progressHandler
        DispatchQueue.main.async {
            self.downloadProgress = pct
            handler?(pct)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        guard let target = downloadTargetURL else { return }
        do {
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.moveItem(at: location, to: target)
            downloadContinuation?.resume(returning: target)
        } catch {
            downloadContinuation?.resume(throwing: error)
        }
        downloadContinuation = nil
        downloadTargetURL = nil
        progressHandler = nil
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let err = error {
            downloadContinuation?.resume(throwing: err)
            downloadContinuation = nil
            downloadTargetURL = nil
            progressHandler = nil
        }
    }
}
