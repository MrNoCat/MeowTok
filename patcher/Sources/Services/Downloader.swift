// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import CryptoKit
import Foundation

enum DownloadError: LocalizedError {
    case http(Int), checksum(expected: String, actual: String), noSpace(need: Int64, have: Int64)

    var errorDescription: String? {
        switch self {
        case .http(let code):
            return T("Сервер вернул %@ при скачивании файла.", String(code))
        case .checksum:
            return T("Контрольная сумма пакета мода не совпала с релизом — файл повреждён при загрузке. Скачай заново.")
        case .noSpace(let need, let have):
            return T("Мало места: нужно ~%@, свободно %@. Освободи место и повтори.", Format.bytes(need), Format.bytes(have))
        }
    }
}

/// URLSession download with byte progress, async/await and cancellation (leak-free & thread-safe).
final class Downloader: NSObject, URLSessionDownloadDelegate {
    private var session: URLSession!
    private let lock = NSLock()
    private var continuation: CheckedContinuation<URL, Error>?
    private var destination: URL?
    private var onProgress: ((Int64, Int64) -> Void)?
    private var task: URLSessionDownloadTask?
    private var lastReport: CFAbsoluteTime = 0

    override init() {
        super.init()
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 60
        cfg.waitsForConnectivity = false
        session = URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }

    func download(_ url: URL, to dest: URL, headers: [String: String] = [:],
                  progress: @escaping (Int64, Int64) -> Void) async throws -> URL {
        guard url.scheme?.lowercased() == "https" else {
            throw DownloadError.http(0)
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<URL, Error>) in
                if Task.isCancelled {
                    c.resume(throwing: CancellationError())
                    return
                }
                lock.lock()
                self.continuation = c
                self.destination = dest
                self.onProgress = progress
                var req = URLRequest(url: url)
                headers.forEach { req.setValue($1, forHTTPHeaderField: $0) }
                let t = self.session.downloadTask(with: req)
                self.task = t
                lock.unlock()
                t.resume()
            }
        } onCancel: { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let t = self.task
            self.lock.unlock()
            t?.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        guard let newURL = request.url, newURL.scheme?.lowercased() == "https" else {
            completionHandler(nil)
            return
        }
        let origHost = task.originalRequest?.url?.host?.lowercased()
        let nextHost = newURL.host?.lowercased()
        if origHost != nextHost {
            var sanitized = request
            for h in ["Authorization", "X-MeowTok-Session", "X-MeowTok-Device",
                      "X-MeowTok-Key", "X-MeowTok-Nonce", "X-MeowTok-Sig"] {
                sanitized.setValue(nil, forHTTPHeaderField: h)
            }
            completionHandler(sanitized)
            return
        }
        completionHandler(request)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        // ~10 UI updates per second is plenty; URLSession calls this every few dozen KB.
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastReport >= 0.1 || totalBytesWritten == totalBytesExpectedToWrite else { return }
        lastReport = now
        onProgress?(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        lock.lock()
        let dest = destination
        lock.unlock()
        guard let dest else { return }
        if let http = downloadTask.response as? HTTPURLResponse, http.statusCode != 200 {
            finish(.failure(DownloadError.http(http.statusCode)))
            return
        }
        do {
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.moveItem(at: location, to: dest)
            finish(.success(dest))
        } catch {
            finish(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            if (error as NSError).code == NSURLErrorCancelled {
                finish(.failure(CancellationError()))
            } else {
                finish(.failure(error))
            }
        }
    }

    private func finish(_ result: Result<URL, Error>) {
        lock.lock()
        let c = continuation
        continuation = nil
        task = nil
        onProgress = nil
        lock.unlock()
        session.finishTasksAndInvalidate()
        c?.resume(with: result)
    }
}

enum FileChecks {
    static func sha256(of url: URL) throws -> String {
        let h = try FileHandle(forReadingFrom: url)
        defer { try? h.close() }
        var hasher = SHA256()
        while true {
            let done: Bool = try autoreleasepool {
                let chunk = try h.read(upToCount: 4 << 20) ?? Data()
                if chunk.isEmpty { return true }
                hasher.update(data: chunk)
                return false
            }
            if done { break }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func freeSpace() -> Int64 {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let v = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return v?.volumeAvailableCapacityForImportantUsage ?? Int64.max
    }

    /// Unpacked bundle (~1.7× the zipped TikTok) + re-zipped output (~1.1×, or ~1.7× stored) + headroom.
    static func ensureSpace(forPatching ipaSize: Int64, stored: Bool = false) throws {
        let need = Int64(Double(ipaSize) * (stored ? 3.8 : 3.2))
        let have = freeSpace()
        if have < need { throw DownloadError.noSpace(need: need, have: have) }
    }
}
