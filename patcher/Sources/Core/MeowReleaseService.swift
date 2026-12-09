// MeowPatcher — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
import Foundation

struct MeowRelease: Identifiable, Equatable {
    let id: String
    let tag: String
    let name: String
    let notes: String
    let modZipURL: URL?
    let modZipName: String?
    let modZipSize: Int64
    let publishedAt: String
}

final class MeowReleaseService: NSObject, ObservableObject, URLSessionDownloadDelegate {
    static let shared = MeowReleaseService()

    @Published var releases: [MeowRelease] = []
    @Published var selectedRelease: MeowRelease?
    @Published var isLoading = false
    @Published var downloadProgress: Double = 0
    @Published var isDownloading = false
    @Published var errorMessage: String?

    private var downloadContinuation: CheckedContinuation<URL, Error>?
    private var downloadTargetURL: URL?
    private lazy var session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 300
        return URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }()

    var cacheDir: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("MeowModCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func cachedModURL(for release: MeowRelease) -> URL? {
        guard let name = release.modZipName else { return nil }
        let u = cacheDir.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    @MainActor
    func fetchReleases() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        guard let url = URL(string: "https://api.github.com/repos/MrNoCat/MeowTok/releases?per_page=25") else { return }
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
            for item in arr {
                let tag = item["tag_name"] as? String ?? ""
                let name = item["name"] as? String ?? tag
                let body = item["body"] as? String ?? ""
                let pub = item["published_at"] as? String ?? ""
                let assets = item["assets"] as? [[String: Any]] ?? []
                var zipURL: URL?
                var zipName: String?
                var zipSize: Int64 = 0
                for a in assets {
                    let aname = a["name"] as? String ?? ""
                    if aname.hasPrefix("meowtok-mod") && aname.hasSuffix(".zip"),
                       let dl = a["browser_download_url"] as? String,
                       let u = URL(string: dl) {
                        zipURL = u
                        zipName = aname
                        zipSize = (a["size"] as? NSNumber)?.int64Value ?? 0
                        break
                    }
                }
                if zipURL != nil {
                    parsed.append(MeowRelease(
                        id: tag,
                        tag: tag,
                        name: name,
                        notes: body,
                        modZipURL: zipURL,
                        modZipName: zipName,
                        modZipSize: zipSize,
                        publishedAt: pub
                    ))
                }
            }
            self.releases = parsed
            if self.selectedRelease == nil || !parsed.contains(where: { $0.id == self.selectedRelease?.id }) {
                self.selectedRelease = parsed.first
            }
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }

    func ensureModDownloaded(for release: MeowRelease) async throws -> URL {
        if let existing = cachedModURL(for: release) {
            return existing
        }
        guard let remote = release.modZipURL, let name = release.modZipName else {
            throw NSError(domain: "MeowRelease", code: -2,
                          userInfo: [NSLocalizedDescriptionKey: "Release has no meowtok-mod.zip asset"])
        }
        let target = cacheDir.appendingPathComponent(name)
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
            var req = URLRequest(url: remote)
            req.setValue("MeowPatcher/2.0", forHTTPHeaderField: "User-Agent")
            self.session.downloadTask(with: req).resume()
        }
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
        let pct = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        DispatchQueue.main.async {
            self.downloadProgress = min(max(pct, 0), 1)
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
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let err = error {
            downloadContinuation?.resume(throwing: err)
            downloadContinuation = nil
            downloadTargetURL = nil
        }
    }
}
