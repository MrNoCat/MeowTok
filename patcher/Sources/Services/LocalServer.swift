// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
import Foundation
import Network

/// Minimal HTTP/1.1 file server bound to 127.0.0.1 only. iOS' installer (installd) fetches the
/// signed IPA from here after it reads the HTTPS manifest. Nothing is reachable from the network.
final class LocalServer {
    static let port: UInt16 = 47555
    static let ipaPath = "/meowtok.ipa"
    private static let maxConnections = 4
    private static let headerTimeoutSec: TimeInterval = 15

    enum Event {
        case requested
        case progress(sent: Int64, total: Int64)
        case finished
        /// The installer closed the connection mid-file; it may or may not come back.
        case interrupted(sent: Int64, total: Int64, String)
        case failed(String)
    }

    private let queue = DispatchQueue(label: "patcher.localserver")
    private var listener: NWListener?
    private var file: URL?
    private var fileSize: Int64 = 0
    private var totalBytesSent: Int64 = 0
    private var onEvent: ((Event) -> Void)?
    private var generation: Int = 0
    private var connections: [ObjectIdentifier: NWConnection] = [:]

    var isRunning: Bool {
        queue.sync { listener != nil }
    }

    func start(serving file: URL, onEvent: @escaping (Event) -> Void) throws {
        try queue.sync {
            stopLocked()
            let sz = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int64) ?? 0
            guard sz > 0 else {
                throw PatchError.failed(T("Файл IPA обрезан при отдаче установщику."))
            }
            generation &+= 1
            let gen = generation
            self.file = file
            self.fileSize = sz
            self.onEvent = onEvent

            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            if let port = NWEndpoint.Port(rawValue: Self.port) {
                params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: port)
            }
            let l = try NWListener(using: params)
            l.newConnectionHandler = { [weak self] conn in
                self?.accept(conn, gen: gen)
            }
            l.stateUpdateHandler = { [weak self] state in
                guard let self, self.generation == gen else { return }
                if case .failed(let err) = state {
                    self.onEvent?(.failed(T("Локальный сервер не запустился (порт %@): %@", String(Self.port), err.localizedDescription)))
                }
            }
            l.start(queue: queue)
            listener = l
        }
    }

    func stop() {
        queue.sync {
            stopLocked()
        }
    }

    private func stopLocked() {
        generation &+= 1
        listener?.cancel()
        listener = nil
        for (_, conn) in connections {
            conn.cancel()
        }
        connections.removeAll()
        file = nil
        fileSize = 0
        totalBytesSent = 0
        onEvent = nil
    }

    private func closeConn(_ conn: NWConnection) {
        connections.removeValue(forKey: ObjectIdentifier(conn))
        conn.cancel()
    }

    // MARK: - HTTP (all methods below run exclusively on `queue`)

    private func accept(_ conn: NWConnection, gen: Int) {
        guard gen == generation, connections.count < Self.maxConnections else {
            conn.cancel()
            return
        }
        let cid = ObjectIdentifier(conn)
        connections[cid] = conn
        conn.stateUpdateHandler = { [weak self] state in
            switch state {
            case .cancelled, .failed:
                self?.connections.removeValue(forKey: cid)
            default:
                break
            }
        }
        conn.start(queue: queue)

        let timeout = DispatchWorkItem { [weak self, weak conn] in
            guard let self, let conn else { return }
            self.closeConn(conn)
        }
        queue.asyncAfter(deadline: .now() + Self.headerTimeoutSec, execute: timeout)
        readHeader(conn, gen: gen, buffer: Data(), timeout: timeout)
    }

    private func readHeader(_ conn: NWConnection, gen: Int, buffer: Data, timeout: DispatchWorkItem) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { [weak self] data, _, done, error in
            guard let self, self.generation == gen else {
                timeout.cancel()
                conn.cancel()
                return
            }
            var buf = buffer
            if let data { buf.append(data) }
            if let end = buf.range(of: Data("\r\n\r\n".utf8)) {
                timeout.cancel()
                self.handle(conn, gen: gen, header: String(decoding: buf[..<end.lowerBound], as: UTF8.self))
            } else if error != nil || done || buf.count > 64 * 1024 {
                timeout.cancel()
                self.closeConn(conn)
            } else {
                self.readHeader(conn, gen: gen, buffer: buf, timeout: timeout)
            }
        }
    }

    private func handle(_ conn: NWConnection, gen: Int, header: String) {
        guard gen == generation else { closeConn(conn); return }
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
            let value = range.dropFirst(6).trimmingCharacters(in: .whitespaces)
            if value.lowercased().hasPrefix("bytes="), !value.contains(",") {
                let spec = String(value.dropFirst(6)).trimmingCharacters(in: .whitespaces)
                let parts = spec.split(separator: "-", omittingEmptySubsequences: false)
                if parts.count == 2 {
                    let s0 = parts[0].trimmingCharacters(in: .whitespaces)
                    let s1 = parts[1].trimmingCharacters(in: .whitespaces)
                    if let a = Int64(s0), a >= 0, a < fileSize {
                        if s1.isEmpty {
                            start = a
                            end = fileSize - 1
                            partial = true
                        } else if let b = Int64(s1), b >= a {
                            start = a
                            end = min(b, fileSize - 1)
                            partial = true
                        } else {
                            return respondRangeNotSatisfiable(conn)
                        }
                    } else if s0.isEmpty, let suffix = Int64(s1), suffix > 0 {
                        start = max(0, fileSize - suffix)
                        end = fileSize - 1
                        partial = true
                    } else {
                        return respondRangeNotSatisfiable(conn)
                    }
                } else {
                    return respondRangeNotSatisfiable(conn)
                }
            }
        }
        let length = end - start + 1
        var head = "HTTP/1.1 \(partial ? "206 Partial Content" : "200 OK")\r\n"
        head += "Content-Type: application/octet-stream\r\n"
        head += "Content-Length: \(length)\r\n"
        head += "Accept-Ranges: bytes\r\n"
        head += "Cache-Control: no-store\r\n"
        if partial { head += "Content-Range: bytes \(start)-\(end)/\(fileSize)\r\n" }
        head += "Connection: close\r\n\r\n"

        if method == "HEAD" {
            conn.send(content: Data(head.utf8), contentContext: .finalMessage, isComplete: true,
                      completion: .contentProcessed { [weak self] _ in
                          self?.closeConn(conn)
                          if self == nil { conn.cancel() }
                      })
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
            guard let self, self.generation == gen else {
                try? handle.close()
                conn.cancel()
                return
            }
            if let err {
                try? handle.close()
                self.closeConn(conn)
                self.onEvent?(.interrupted(sent: 0, total: length, err.localizedDescription))
                return
            }
            self.pump(conn, gen: gen, handle: handle, remaining: length, sent: 0, total: length, rangeStart: start, rangeEnd: end, partial: partial, lastProgressReport: 0)
        })
    }

    private func pump(_ conn: NWConnection, gen: Int, handle: FileHandle, remaining: Int64, sent: Int64, total: Int64, rangeStart: Int64, rangeEnd: Int64, partial: Bool, lastProgressReport: CFAbsoluteTime) {
        guard gen == generation else {
            try? handle.close()
            closeConn(conn)
            return
        }
        if remaining <= 0 {
            try? handle.close()
            // Avoid declaring finished on a small tail/header probe range from installd, while allowing >50% resumes.
            let finishedFull = !partial || (rangeEnd >= fileSize - 1 && (rangeStart == 0 || totalBytesSent >= fileSize || sent >= fileSize / 2))
            let cb = onEvent
            conn.send(content: nil, contentContext: .finalMessage, isComplete: true,
                      completion: .contentProcessed { [weak self] _ in
                          self?.closeConn(conn)
                          if self == nil { conn.cancel() }
                      })
            if finishedFull {
                cb?(.finished)
            }
            return
        }
        let n = Int(min(remaining, 1 << 20))
        let chunk: Data = autoreleasepool {
            (try? handle.read(upToCount: n)) ?? Data()
        }
        if chunk.isEmpty {
            try? handle.close()
            closeConn(conn)
            onEvent?(.failed(T("Файл IPA обрезан при отдаче установщику.")))
            return
        }
        conn.send(content: chunk, completion: .contentProcessed { [weak self] err in
            guard let self, self.generation == gen else {
                try? handle.close()
                conn.cancel()
                return
            }
            if let err {
                try? handle.close()
                self.closeConn(conn)
                self.onEvent?(.interrupted(sent: sent, total: total, err.localizedDescription))
                return
            }
            let s = sent + Int64(chunk.count)
            self.totalBytesSent += Int64(chunk.count)
            let rem = remaining - Int64(chunk.count)
            let now = CFAbsoluteTimeGetCurrent()
            var nextReport = lastProgressReport
            if rem <= 0 || now - lastProgressReport >= 0.1 {
                nextReport = now
                self.onEvent?(.progress(sent: s, total: total))
            }
            self.pump(conn, gen: gen, handle: handle, remaining: rem, sent: s, total: total, rangeStart: rangeStart, rangeEnd: rangeEnd, partial: partial, lastProgressReport: nextReport)
        })
    }

    private func respondRangeNotSatisfiable(_ conn: NWConnection) {
        let r = "HTTP/1.1 416 Range Not Satisfiable\r\nContent-Range: bytes */\(fileSize)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        conn.send(content: Data(r.utf8), contentContext: .finalMessage, isComplete: true,
                  completion: .contentProcessed { [weak self] _ in
                      self?.closeConn(conn)
                      if self == nil { conn.cancel() }
                  })
    }

    private func respond(_ conn: NWConnection, status: String) {
        let r = "HTTP/1.1 \(status)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        conn.send(content: Data(r.utf8), contentContext: .finalMessage, isComplete: true,
                  completion: .contentProcessed { [weak self] _ in
                      self?.closeConn(conn)
                      if self == nil { conn.cancel() }
                  })
    }
}
