// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import Foundation
import Darwin
import UIKit

/// 1.2.0: a short timing log of the last builds, so a slow or stuck step can be told from the outside
/// (owner: «зависает на "Упаковка IPA" минут на 10»). Plain text in the patcher's own storage; the owner sends it
/// from Settings («Журнал сборки → Поделиться»). Nothing is sent anywhere by itself.
enum BuildLog {
    private static let queue = DispatchQueue(label: "meowtok.buildlog", qos: .utility)
    static var url: URL { AppPaths.buildLog }
    private static let maxLines = 400
    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()

    /// Starts a new build section with what matters for speed: free space, Low Power Mode, foreground state.
    @MainActor static func begin(_ what: String) {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let free = (try? URL(fileURLWithPath: NSHomeDirectory())
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage ?? -1
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let thermal = ProcessInfo.processInfo.thermalState.rawValue
        add("=== \(what) · MeowPatcher \(v) · iOS \(UIDevice.current.systemVersion) · free \(free / 1_000_000) MB"
            + " · lowPower \(lowPower) · thermal \(thermal)")
    }

    /// Memory this app uses as iOS counts it for its kill limit (phys_footprint), and the app's foreground state.
    static func footprint() -> String {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        let mb = kr == KERN_SUCCESS ? "\(info.phys_footprint / 1_048_576) MB" : "?"
        return "mem \(mb) · lowPower \(ProcessInfo.processInfo.isLowPowerModeEnabled) · thermal \(ProcessInfo.processInfo.thermalState.rawValue)"
    }

    // MARK: Main-thread watch (1.2.2)
    // The owner's 1.2.1 log showed the IPA ready in 29 s while the screen stayed on «IPA упакован, завершаю». This
    // pings the main thread every second for 15 minutes from the start of a build; a pause of 3 s or more
    // (the UI frozen) is written to the log with its length.
    private static let watchQueue = DispatchQueue(label: "meowtok.mainwatch", qos: .utility)
    private static var watchTimer: DispatchSourceTimer?
    private static var lastBeat = Date()
    private static var stall: Date?
    private static var watchUntil = Date.distantPast

    static func watchMainThread(for seconds: TimeInterval = 900) {
        watchQueue.async {
            watchUntil = Date().addingTimeInterval(seconds)
            guard watchTimer == nil else { return }
            lastBeat = Date()
            let t = DispatchSource.makeTimerSource(queue: watchQueue)
            t.schedule(deadline: .now() + 1, repeating: 1)
            t.setEventHandler {
                let now = Date()
                if now > watchUntil {
                    watchTimer?.cancel(); watchTimer = nil; return
                }
                let gap = now.timeIntervalSince(lastBeat)
                if gap >= 3 {
                    if stall == nil { stall = lastBeat; add("main thread busy since \(Int(gap)) s") }
                } else if let s = stall {
                    add("main thread free again after \(Int(now.timeIntervalSince(s))) s")
                    stall = nil
                }
                DispatchQueue.main.async { watchQueue.async { lastBeat = Date() } }
            }
            watchTimer = t
            t.resume()
        }
    }

    static func stopMainThreadWatch() {
        watchQueue.async {
            watchTimer?.cancel()
            watchTimer = nil
            stall = nil
            watchUntil = Date.distantPast
        }
    }

    static func add(_ line: String) {
        let now = Date()
        queue.async {
            // DateFormatter is not thread-safe: format on the log's own queue (lines come from the patch thread too).
            let text = "\(stamp.string(from: now))  \(line)\n"
            let fm = FileManager.default
            var lines = (try? String(contentsOf: url, encoding: .utf8))?.components(separatedBy: "\n") ?? []
            if lines.last == "" { lines.removeLast() }
            lines.append(contentsOf: text.dropLast().components(separatedBy: "\n"))
            if lines.count > maxLines { lines.removeFirst(lines.count - maxLines) }
            let out = lines.joined(separator: "\n") + "\n"
            if !fm.fileExists(atPath: url.path) { fm.createFile(atPath: url.path, contents: nil) }
            try? out.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}
