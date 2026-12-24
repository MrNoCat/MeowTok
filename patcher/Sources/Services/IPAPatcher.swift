// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import Foundation

enum PatchStage: Int {
    case unzip, patch, sign, zip

    var title: String {
        switch self {
        case .unzip: return T("Распаковка TikTok")
        case .patch: return T("Вшиваю мод")
        case .sign: return T("Подпись")
        case .zip: return T("Упаковка IPA")
        }
    }
}

/// Bundle ID and version of an IPA, read from Payload/*.app/Info.plist inside the zip without unpacking it.
enum IPAInfo {
    static func read(_ ipa: URL, fileName: String) -> (bundleID: String?, version: String?) {
        var bundle = [CChar](repeating: 0, count: 256)
        var version = [CChar](repeating: 0, count: 64)
        if ct_ipa_info(ipa.path, &bundle, Int32(bundle.count), &version, Int32(version.count)) == 0 {
            let b = String(cString: bundle), v = String(cString: version)
            return (b.isEmpty ? nil : b, v.isEmpty ? nil : v)
        }
        // Unreadable plist: fall back to a version in the file name ("TikTok_v47.5.0-….ipa").
        let re = try? NSRegularExpression(pattern: "(\\d+\\.\\d+(?:\\.\\d+)?)")
        let m = re?.firstMatch(in: fileName, range: NSRange(fileName.startIndex..., in: fileName))
        return (nil, m.flatMap { Range($0.range(at: 1), in: fileName) }.map { String(fileName[$0]) })
    }
}

struct PatchOptions: Equatable {
    var bundleID: String
    var displayName: String
    var icon: IconChoice
    var removeExtensions: Bool

    enum IconChoice: Equatable {
        case meowtok, tiktok, custom(URL)
    }
}

struct PatchReport {
    let inputBundleID: String
    let inputVersion: String
    let modTargetVersion: String
    let warnings: [String]
}

enum PatchError: LocalizedError {
    case failed(String)

    var errorDescription: String? {
        if case .failed(let why) = self { return why }
        return nil
    }
}

/// Injects the mod into the user's TikTok IPA and signs it, all on the device, through the vendored
/// zsign (C++/OpenSSL, MIT) — the same C++ entry point that patcher/tests/run-tests.sh exercises on Linux.
enum IPAPatcher {
    private final class StageBox {
        let fn: (PatchStage) -> Void
        let progress: (Double) -> Void
        init(_ fn: @escaping (PatchStage) -> Void, _ progress: @escaping (Double) -> Void) {
            self.fn = fn
            self.progress = progress
        }
    }

    private final class CancelBox {
        let flag: UnsafeMutablePointer<Int32>
        init() {
            flag = UnsafeMutablePointer<Int32>.allocate(capacity: 1)
            flag.initialize(to: 0)
        }
        func cancel() { ct_set_cancel(flag) }
        deinit { flag.deallocate() }
    }

    /// `credentials == nil` → ad-hoc signature (for exporting to SideStore / eSign / TrollStore).
    /// `zipLevel` 0 stores everything (install: the file only travels over 127.0.0.1, so speed wins);
    /// `onProgress` gets 0…1 of the packing stage.
    static func patch(tiktok: URL, modDir: URL, output: URL, workDir: URL, options: PatchOptions, iconFile: URL?,
                      credentials: CertificateStore.Materialized?, zipLevel: Int32, preSigned: Bool = false,
                      displayVersion: String? = nil, updateName: String? = nil, betaTicket: String? = nil,
                      onStage: @escaping (PatchStage) -> Void,
                      onProgress: @escaping (Double) -> Void) async throws -> PatchReport {
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
        let cancelBox = CancelBox()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<PatchReport, Error>) in
                // zsign is synchronous and CPU-heavy: keep it off the cooperative pool. 1.2.0: on a thread of
                // user-initiated priority — a plain detached thread runs at default QoS, which iOS throttles hard in
                // Low Power Mode (part of the owner's «зависает на упаковке… возможно, энергосбережение»).
                let worker = Thread {
                    let box = Unmanaged.passRetained(StageBox(onStage, onProgress)).toOpaque()
                    defer { Unmanaged<StageBox>.fromOpaque(box).release() }
                    var report = CTPatchReport()
                    var err = [CChar](repeating: 0, count: 4096)
                    let rc: Int32 = withCStrings([
                        tiktok.path, modDir.path, output.path, workDir.path,
                        options.bundleID, options.displayName, iconFile?.path ?? "",
                        credentials?.p12.path ?? "", credentials?.password ?? "", credentials?.provision.path ?? "",
                        displayVersion ?? "", updateName ?? "", betaTicket ?? "",
                    ]) { s in
                        var cfg = CTPatchConfig()
                        cfg.tiktokIPA = s[0]
                        cfg.modDir = s[1]
                        cfg.outputIPA = s[2]
                        cfg.workDir = s[3]
                        cfg.bundleID = s[4]
                        cfg.displayName = s[5]
                        cfg.iconPNG = s[6]
                        if credentials != nil {
                            cfg.p12Path = s[7]
                            cfg.password = s[8]
                            cfg.provisionPath = s[9]
                        }
                        cfg.removeExtensions = options.removeExtensions ? 1 : 0
                        cfg.zipLevel = zipLevel
                        cfg.preSigned = preSigned ? 1 : 0
                        cfg.displayVersion = s[10]
                        cfg.updateName = s[11]
                        cfg.betaTicket = s[12]
                        cfg.cancelFlag = cancelBox.flag
                        cfg.onProgress = { stage, done, total, ctx in
                            // 1.2.1: the markers after packing go to the build log only.
                            if stage.rawValue > CTStageZip.rawValue {
                                let names = [4: "zip entries written", 5: "zip closed", 6: "unpacked app moved aside"]
                                BuildLog.add("\(names[Int(stage.rawValue)] ?? "stage \(stage.rawValue)") · \(BuildLog.footprint())")
                                return
                            }
                            guard let ctx, total > 0 else { return }
                            Unmanaged<StageBox>.fromOpaque(ctx).takeUnretainedValue().progress(Double(done) / Double(total))
                        }
                        return ct_patch_ipa(&cfg, { stage, ctx in
                            guard let ctx, let s = PatchStage(rawValue: Int(stage.rawValue)) else { return }
                            Unmanaged<StageBox>.fromOpaque(ctx).takeUnretainedValue().fn(s)
                        }, box, &report, &err, Int32(err.count))
                    }
                    // Keep cancelBox alive until ct_patch_ipa has completely exited.
                    _ = cancelBox
                    BuildLog.add("bridge returned rc=\(rc)")
                    if rc == 0 {
                        c.resume(returning: PatchReport(
                            inputBundleID: string(&report.bundleID),
                            inputVersion: string(&report.version),
                            modTargetVersion: string(&report.modTargetVersion),
                            warnings: string(&report.warnings).split(separator: "\n").map { L10n.bridge(String($0)) }))
                    } else if rc == -2 {
                        c.resume(throwing: CancellationError())
                    } else {
                        let msg = String(cString: err)
                            .replacingOccurrences(of: ">>> ", with: "")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        c.resume(throwing: PatchError.failed(msg.isEmpty ? T("zsign вернул ошибку") : L10n.bridge(msg)))
                    }
                }
                worker.qualityOfService = .userInitiated
                worker.stackSize = 8 << 20
                worker.start()
            }
        } onCancel: {
            cancelBox.cancel()
        }
    }

    static func unzip(_ zip: URL, to dir: URL) throws {
        if ct_unzip(zip.path, dir.path) != 0 {
            throw PatchError.failed(T("Не удалось распаковать пакет мода (%@).", zip.lastPathComponent))
        }
    }

    /// Keeps C copies of the strings alive for the duration of `body`.
    private static func withCStrings<R>(_ strings: [String], _ body: ([UnsafePointer<CChar>]) -> R) -> R {
        var dup: [UnsafeMutablePointer<CChar>] = []
        dup.reserveCapacity(strings.count)
        for s in strings {
            if let p = strdup(s) {
                dup.append(p)
            } else if let empty = calloc(1, 1)?.assumingMemoryBound(to: CChar.self) {
                dup.append(empty)
            }
        }
        defer {
            for p in dup {
                let n = strlen(p)
                if n > 0 { ct_secure_zero(p, n) }
                free(p)
            }
        }
        return body(dup.map { UnsafePointer($0) })
    }

    private static func string<T>(_ tuple: inout T) -> String {
        withUnsafeBytes(of: &tuple) { raw in
            guard let base = raw.bindMemory(to: CChar.self).baseAddress else { return "" }
            return String(cString: base)
        }
    }
}
