// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import Foundation
import Network

/// Minimal HTTP/1.1 file server bound to 127.0.0.1 only. iOS' installer (installd) fetches the
/// signed IPA from here after it reads the HTTPS manifest. Nothing is reachable from the network.
final class LocalServer {
    static let port: UInt16 = 47555
    static let ipaPath = "/meowtok.ipa"

    enum Event {
        case requested
        case progress(sent: Int64, total: Int64)
        case finished
        /// The installer closed the connection mid-file; it may or may not come back.
        case interrupted(sent: Int64, total: Int64, String)
        case failed(String)
    }

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "patcher.localserver")
    private var file: URL?
    private var fileSize: Int64 = 0
    private var onEvent: ((Event) -> Void)?

    var isRunning: Bool { listener != nil }

    func start(serving file: URL, onEvent: @escaping (Event) -> Void) throws {
        stop()
        self.file = file
        self.fileSize = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int64) ?? 0
        self.onEvent = onEvent

        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        if let port = NWEndpoint.Port(rawValue: Self.port) {
            params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: port)
        }
        let l = try NWListener(using: params)
        l.newConnectionHandler = { [weak self] conn in self?.accept(conn) }
        l.stateUpdateHandler = { [weak self] state in
            if case .failed(let err) = state {
                self?.onEvent?(.failed(T("Локальный сервер не запустился (порт %@): %@", String(Self.port), err.localizedDescription)))
            }
        }
        l.start(queue: queue)
        listener = l
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    // MARK: - HTTP

    private func accept(_ conn: NWConnection) {
        conn.start(queue: queue)
        readHeader(conn, buffer: Data())
    }

    private func readHeader(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { [weak self] data, _, done, error in
            guard let self else { return }
            var buf = buffer
            if let data { buf.append(data) }
            if let end = buf.range(of: Data("\r\n\r\n".utf8)) {
                self.handle(conn, header: String(decoding: buf[..<end.lowerBound], as: UTF8.self))
            } else if error != nil || done || buf.count > 64 * 1024 {
                conn.cancel()
            } else {
                self.readHeader(conn, buffer: buf)
            }
        }
    }

    private func handle(_ conn: NWConnection, header: String) {
        let lines = header.components(separatedBy: "\r\n")
        let parts = (lines.first ?? "").split(separator: " ")
        guard parts.count >= 2 else { return respond(conn, status: "400 Bad Request") }
        let method = String(parts[0])
        let path = String(parts[1]).components(separatedBy: "?").first ?? ""
        guard method == "GET" || method == "HEAD" else { return respond(conn, status: "405 Method Not Allowed") }
        guard path == Self.ipaPath, let file, fileSize > 0 else { return respond(conn, status: "404 Not Found") }

        // Optional single range "bytes=a-" / "bytes=a-b" in case installd resumes.
        var start: Int64 = 0
        var end: Int64 = fileSize - 1
        var partial = false
        if let range = lines.first(where: { $0.lowercased().hasPrefix("range:") }) {
            let spec = range.split(separator: "=").last.map(String.init) ?? ""
            let ab = spec.split(separator: "-", omittingEmptySubsequences: false).map { Int64($0.trimmingCharacters(in: .whitespaces)) }
            if ab.count == 2, let a = ab[0], a >= 0, a < fileSize {
                let candidateEnd = ab[1].map { min($0, fileSize - 1) } ?? (fileSize - 1)
                if a <= candidateEnd {
                    start = a
                    end = candidateEnd
                    partial = true
                }
            }
        }
        let length = end - start + 1
        var head = "HTTP/1.1 \(partial ? "206 Partial Content" : "200 OK")\r\n"
        head += "Content-Type: application/octet-stream\r\n"
        head += "Content-Length: \(length)\r\n"
        head += "Accept-Ranges: bytes\r\n"
        if partial { head += "Content-Range: bytes \(start)-\(end)/\(fileSize)\r\n" }
        head += "Connection: close\r\n\r\n"

        if method == "HEAD" {
            conn.send(content: Data(head.utf8), contentContext: .finalMessage, isComplete: true,
                      completion: .contentProcessed { _ in conn.cancel() })
            return
        }
        guard let handle = try? FileHandle(forReadingFrom: file) else {
            return respond(conn, status: "500 Internal Server Error")
        }
        do { try handle.seek(toOffset: UInt64(start)) } catch {
            try? handle.close()
            return respond(conn, status: "500 Internal Server Error")
        }
        onEvent?(.requested)
        conn.send(content: Data(head.utf8), completion: .contentProcessed { [weak self] err in
            if err != nil { try? handle.close(); conn.cancel(); return }
            self?.pump(conn, handle: handle, remaining: length, sent: 0, total: length)
        })
    }

    private func pump(_ conn: NWConnection, handle: FileHandle, remaining: Int64, sent: Int64, total: Int64) {
        if remaining <= 0 {
            try? handle.close()
            conn.send(content: nil, contentContext: .finalMessage, isComplete: true,
                      completion: .contentProcessed { _ in conn.cancel() })
            if total >= fileSize {
                onEvent?(.finished)
            }
            return
        }
        let n = Int(min(remaining, 1 << 20))
        let chunk = (try? handle.read(upToCount: n)) ?? Data()
        if chunk.isEmpty {
            try? handle.close()
            conn.cancel()
            onEvent?(.failed(T("Файл IPA обрезан при отдаче установщику.")))
            return
        }
        conn.send(content: chunk, completion: .contentProcessed { [weak self] err in
            guard let self else { try? handle.close(); return }
            if let err {
                try? handle.close()
                conn.cancel()
                self.onEvent?(.interrupted(sent: sent, total: total, err.localizedDescription))
                return
            }
            let s = sent + Int64(chunk.count)
            self.onEvent?(.progress(sent: s, total: total))
            self.pump(conn, handle: handle, remaining: remaining - Int64(chunk.count), sent: s, total: total)
        })
    }

    private func respond(_ conn: NWConnection, status: String) {
        let r = "HTTP/1.1 \(status)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        conn.send(content: Data(r.utf8), contentContext: .finalMessage, isComplete: true,
                  completion: .contentProcessed { _ in conn.cancel() })
    }
}
