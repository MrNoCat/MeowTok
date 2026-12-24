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

/// Shared bounded, redirect-blocking HTTP client for API / JSON / manifest calls so custom auth headers
/// can never leak on 3xx redirects and oversized responses cannot exhaust device memory.
final class SafeHTTP: NSObject, URLSessionDataDelegate {
    private let allowHTTPSRedirects: Bool
    private let maxBytes: Int
    private var buffer = Data()
    private var response: URLResponse?
    private var overflowed = false
    private var cancelled = false
    private var task: URLSessionDataTask?
    private var continuation: CheckedContinuation<(Data, URLResponse), Error>?
    private let lock = NSLock()

    private init(allowHTTPSRedirects: Bool, maxBytes: Int) {
        self.allowHTTPSRedirects = allowHTTPSRedirects
        self.maxBytes = maxBytes
    }

    static func data(for request: URLRequest, maxBytes: Int = 5 * 1024 * 1024,
                     allowHTTPSRedirects: Bool = false) async throws -> (Data, URLResponse) {
        guard request.url?.scheme?.lowercased() == "https" else {
            throw DownloadError.http(0)
        }
        let worker = SafeHTTP(allowHTTPSRedirects: allowHTTPSRedirects, maxBytes: maxBytes)
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = request.timeoutInterval > 0 ? request.timeoutInterval : 20
        cfg.timeoutIntervalForResource = 45
        let session = URLSession(configuration: cfg, delegate: worker, delegateQueue: nil)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { c in
                worker.lock.lock()
                if Task.isCancelled || worker.cancelled {
                    worker.lock.unlock()
                    session.invalidateAndCancel()
                    c.resume(throwing: CancellationError())
                    return
                }
                worker.continuation = c
                let t = session.dataTask(with: request)
                worker.task = t
                t.resume()
                session.finishTasksAndInvalidate()
                worker.lock.unlock()
            }
        } onCancel: {
            worker.lock.lock()
            worker.cancelled = true
            let t = worker.task
            worker.lock.unlock()
            t?.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        guard allowHTTPSRedirects, request.url?.scheme?.lowercased() == "https" else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        self.response = response
        if response.expectedContentLength > Int64(maxBytes) {
            overflowed = true
            completionHandler(.cancel)
            return
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard !overflowed else { return }
        if buffer.count + data.count > maxBytes {
            overflowed = true
            buffer.removeAll(keepingCapacity: false)
            dataTask.cancel()
            return
        }
        buffer.append(data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        let c = continuation
        continuation = nil
        self.task = nil
        lock.unlock()
        guard let c else { return }
        if overflowed {
            c.resume(throwing: DownloadError.http(413))
        } else if let error {
            c.resume(throwing: (error as NSError).code == NSURLErrorCancelled ? CancellationError() : error)
        } else if let resp = response {
            c.resume(returning: (buffer, resp))
        } else {
            c.resume(throwing: DownloadError.http(0))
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
    private var cancelled = false
    private var maxBytes: Int64 = 1_536 * 1024 * 1024
    private var lastReport: CFAbsoluteTime = 0

    override init() {
        super.init()
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 60
        cfg.timeoutIntervalForResource = 1800
        cfg.waitsForConnectivity = false
        session = URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }

    func download(_ url: URL, to dest: URL, headers: [String: String] = [:],
                  maxBytes: Int64 = 1_536 * 1024 * 1024,
                  progress: @escaping (Int64, Int64) -> Void) async throws -> URL {
        guard url.scheme?.lowercased() == "https" else {
            session.finishTasksAndInvalidate()
            throw DownloadError.http(0)
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<URL, Error>) in
                lock.lock()
                if Task.isCancelled || self.cancelled {
                    lock.unlock()
                    self.session.finishTasksAndInvalidate()
                    c.resume(throwing: CancellationError())
                    return
                }
                self.continuation = c
                self.destination = dest
                self.onProgress = progress
                self.maxBytes = maxBytes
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
            self.cancelled = true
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
        let origURL = task.originalRequest?.url
        let sameOrigin = (origURL?.scheme?.lowercased() == newURL.scheme?.lowercased()) &&
                         (origURL?.host?.lowercased() == newURL.host?.lowercased()) &&
                         ((origURL?.port ?? 443) == (newURL.port ?? 443))
        if !sameOrigin {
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
        lock.lock()
        let cap = maxBytes
        let now = CFAbsoluteTimeGetCurrent()
        let shouldReport = (now - lastReport >= 0.1) || (totalBytesWritten == totalBytesExpectedToWrite)
        let cb = shouldReport ? onProgress : nil
        if shouldReport { lastReport = now }
        lock.unlock()
        if totalBytesWritten > cap || (totalBytesExpectedToWrite > 0 && totalBytesExpectedToWrite > cap) {
            downloadTask.cancel()
            finish(.failure(DownloadError.http(413)))
            return
        }
        cb?(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        lock.lock()
        let dest = destination
        let cap = maxBytes
        lock.unlock()
        guard let dest else { return }
        if let http = downloadTask.response as? HTTPURLResponse, http.statusCode != 200 {
            finish(.failure(DownloadError.http(http.statusCode)))
            return
        }
        if let attrs = try? FileManager.default.attributesOfItem(atPath: location.path),
           let sz = attrs[.size] as? Int64, sz > cap {
            finish(.failure(DownloadError.http(413)))
            return
        }
        do {
            let fm = FileManager.default
            if fm.fileExists(atPath: dest.path) {
                _ = try fm.replaceItemAt(dest, withItemAt: location)
            } else {
                try fm.moveItem(at: location, to: dest)
            }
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
        } else {
            // Safety net: if the task finished without triggering didFinishDownloadingTo, resume cleanly.
            finish(.failure(DownloadError.http(0)))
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
