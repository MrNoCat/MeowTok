// MeowPatcher — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
import Foundation
import UIKit

struct BuiltIPAItem: Identifiable, Equatable {
    let id: String
    let url: URL
    let name: String
    let sizeBytes: Int64
    let modifiedAt: Date
}

final class MeowPatcherEngine: ObservableObject {
    static let shared = MeowPatcherEngine()

    @Published var sourceIPAURL: URL?
    @Published var sourceIPAName: String?
    @Published var localModZipURL: URL?

    // Build options
    @Published var customDisplayName: String = ""
    @Published var customBundleID: String = ""
    @Published var removeExtensions: Bool = true
    @Published var enableFileSharing: Bool = true
    @Published var trollStorePreSigned: Bool = false
    @Published var fastZip: Bool = true
    @Published var customIconImage: UIImage?

    // Live pipeline state
    @Published var isBuilding: Bool = false
    @Published var stageLabel: String = ""
    @Published var progress: Double = 0
    @Published var lastBuiltIPA: URL?
    @Published var lastError: String?
    @Published var logLines: [String] = []
    @Published var library: [BuiltIPAItem] = []

    var documentsDir: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
    }

    var builtDir: URL {
        let d = documentsDir.appendingPathComponent("MeowTok-IPAs", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    var importsDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let d = base.appendingPathComponent("Imports", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    private init() {
        let savedIPA = importsDir.appendingPathComponent("TikTok.ipa")
        if FileManager.default.fileExists(atPath: savedIPA.path) {
            sourceIPAURL = savedIPA
            sourceIPAName = UserDefaults.standard.string(forKey: "meowpatcher.sourceName") ?? "TikTok.ipa"
        }
        refreshLibrary()
    }

    func appendLog(_ line: String) {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        let stamped = "[\(df.string(from: Date()))] \(line)"
        DispatchQueue.main.async {
            self.logLines.append(stamped)
            if self.logLines.count > 250 { self.logLines.removeFirst(self.logLines.count - 250) }
        }
    }

    func importSourceIPA(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let dst = importsDir.appendingPathComponent("TikTok.ipa")
        do {
            try? FileManager.default.removeItem(at: dst)
            try FileManager.default.copyItem(at: url, to: dst)
            let name = url.lastPathComponent
            UserDefaults.standard.set(name, forKey: "meowpatcher.sourceName")
            DispatchQueue.main.async {
                self.sourceIPAURL = dst
                self.sourceIPAName = name
                self.lastError = nil
            }
            appendLog("Imported source IPA: \(name)")
        } catch {
            DispatchQueue.main.async { self.lastError = error.localizedDescription }
        }
    }

    func importLocalModZip(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let dst = importsDir.appendingPathComponent(url.lastPathComponent)
        do {
            try? FileManager.default.removeItem(at: dst)
            try FileManager.default.copyItem(at: url, to: dst)
            DispatchQueue.main.async { self.localModZipURL = dst }
            appendLog("Imported local mod zip: \(url.lastPathComponent)")
        } catch {
            DispatchQueue.main.async { self.lastError = error.localizedDescription }
        }
    }

    func refreshLibrary() {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(at: builtDir, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]) else {
            return
        }
        let items: [BuiltIPAItem] = urls.compactMap { u in
            guard u.pathExtension.lowercased() == "ipa" else { return nil }
            let vals = try? u.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            return BuiltIPAItem(
                id: u.lastPathComponent,
                url: u,
                name: u.lastPathComponent,
                sizeBytes: Int64(vals?.fileSize ?? 0),
                modifiedAt: vals?.contentModificationDate ?? Date()
            )
        }.sorted { $0.modifiedAt > $1.modifiedAt }
        DispatchQueue.main.async { self.library = items }
    }

    func deleteBuiltIPA(_ item: BuiltIPAItem) {
        try? FileManager.default.removeItem(at: item.url)
        if lastBuiltIPA == item.url { lastBuiltIPA = nil }
        refreshLibrary()
    }

    func clearManualSourceIPA() {
        try? FileManager.default.removeItem(at: importsDir.appendingPathComponent("TikTok.ipa"))
        UserDefaults.standard.removeObject(forKey: "meowpatcher.sourceName")
        DispatchQueue.main.async {
            self.sourceIPAURL = nil
            self.sourceIPAName = nil
        }
    }

    @MainActor
    func buildIPA() async {
        guard !isBuilding else { return }
        let hasRemoteIPA = MeowReleaseService.shared.bestRemoteTikTokIPA != nil
        guard sourceIPAURL != nil || hasRemoteIPA else {
            lastError = L("Нужен расшифрованный TikTok .ipa или релиз на GitHub")
            return
        }

        isBuilding = true
        lastError = nil
        lastBuiltIPA = nil
        progress = 0.01
        logLines.removeAll()

        defer {
            isBuilding = false
            refreshLibrary()
        }

        do {
            let ipaURL: URL
            if let manual = sourceIPAURL {
                ipaURL = manual
                appendLog("Using local TikTok IPA: \(sourceIPAName ?? manual.lastPathComponent)")
            } else {
                stageLabel = L("Скачивание TikTok IPA с GitHub…")
                appendLog("Downloading \(MeowReleaseService.shared.bestRemoteTikTokIPA?.name ?? "TikTok.ipa") from GitHub…")
                ipaURL = try await MeowReleaseService.shared.ensureTikTokIPADownloaded { [weak self] pct in
                    self?.progress = 0.01 + pct * 0.14
                }
                appendLog("TikTok IPA ready: \(ipaURL.lastPathComponent)")
            }

            let modZip: URL
            let versionTag: String
            if let local = localModZipURL {
                modZip = local
                versionTag = "custom"
                appendLog("Using local mod zip: \(local.lastPathComponent)")
            } else if let rel = MeowReleaseService.shared.selectedRelease {
                stageLabel = L("Скачать мод")
                appendLog("Downloading MeowTok \(rel.tag)…")
                modZip = try await MeowReleaseService.shared.ensureModDownloaded(for: rel) { [weak self] pct in
                    self?.progress = 0.15 + pct * 0.05
                }
                versionTag = rel.tag.trimmingCharacters(in: CharacterSet(charactersIn: "v"))
            } else {
                throw NSError(domain: "MeowPatcher", code: -1,
                              userInfo: [NSLocalizedDescriptionKey: "No MeowTok release selected"])
            }

            let opts = (
                displayName: customDisplayName.trimmingCharacters(in: .whitespacesAndNewlines),
                bundleID: customBundleID.trimmingCharacters(in: .whitespacesAndNewlines),
                removeExt: removeExtensions,
                fileSharing: enableFileSharing,
                preSigned: trollStorePreSigned,
                zipLevel: fastZip ? 0 : 4,
                icon: customIconImage,
                certReady: MeowCertVault.shared.isReadyForSigning,
                p12: MeowCertVault.shared.p12URL.path,
                pw: MeowCertVault.shared.loadPassword() ?? "",
                prov: MeowCertVault.shared.provisionURL.path
            )

            let outName = "MeowTok_\(versionTag)\(opts.preSigned ? "_TrollStore" : "").ipa"
            let finalURL = builtDir.appendingPathComponent(outName)

            let built = try await Task.detached(priority: .userInitiated) { [weak self] () throws -> URL in
                guard let self = self else { throw CancellationError() }
                let fm = FileManager.default
                let workDir = fm.temporaryDirectory.appendingPathComponent("MeowPatchWork_\(UUID().uuidString)", isDirectory: true)
                let ipaExtract = workDir.appendingPathComponent("ipa", isDirectory: true)
                let modExtract = workDir.appendingPathComponent("mod", isDirectory: true)
                try fm.createDirectory(at: ipaExtract, withIntermediateDirectories: true)
                try fm.createDirectory(at: modExtract, withIntermediateDirectories: true)
                defer { try? fm.removeItem(at: workDir) }

                // 1. Extract TikTok IPA
                await self.setStage(L("Распаковка TikTok IPA…"), progress: 0.08)
                self.appendLog("Extracting \(ipaURL.lastPathComponent)…")
                try self.runUnzip(zipPath: ipaURL.path, outDir: ipaExtract.path, baseProgress: 0.08, span: 0.30)

                // 2. Extract Mod ZIP
                await self.setStage(L("Распаковка пакета MeowTok…"), progress: 0.40)
                self.appendLog("Extracting \(modZip.lastPathComponent)…")
                try self.runUnzip(zipPath: modZip.path, outDir: modExtract.path, baseProgress: 0.40, span: 0.05)

                // 3. Locate Payload/*.app
                let payloadDir = ipaExtract.appendingPathComponent("Payload", isDirectory: true)
                let apps = (try? fm.contentsOfDirectory(at: payloadDir, includingPropertiesForKeys: nil)) ?? []
                guard let appDir = apps.first(where: { $0.pathExtension == "app" }) else {
                    throw NSError(domain: "MeowPatcher", code: -10,
                                  userInfo: [NSLocalizedDescriptionKey: "Payload/*.app not found inside IPA"])
                }
                self.appendLog("Found app bundle: \(appDir.lastPathComponent)")

                // 4. Inject MeowTok.dylib + Frameworks + Bundle + Info.plist
                await self.setStage(L("Внедрение MeowTok.dylib и ресурсов…"), progress: 0.48)
                let frameworksDir = appDir.appendingPathComponent("Frameworks", isDirectory: true)
                try fm.createDirectory(at: frameworksDir, withIntermediateDirectories: true)

                let dylibSrc = modExtract.appendingPathComponent("MeowTok.dylib")
                guard fm.fileExists(atPath: dylibSrc.path) else {
                    throw NSError(domain: "MeowPatcher", code: -11,
                                  userInfo: [NSLocalizedDescriptionKey: "MeowTok.dylib missing in mod package"])
                }
                let dylibDst = frameworksDir.appendingPathComponent("MeowTok.dylib")
                try? fm.removeItem(at: dylibDst)
                try fm.copyItem(at: dylibSrc, to: dylibDst)
                self.appendLog("Copied MeowTok.dylib → Frameworks/")

                let modFrameworks = modExtract.appendingPathComponent("Frameworks", isDirectory: true)
                if let fwItems = try? fm.contentsOfDirectory(at: modFrameworks, includingPropertiesForKeys: nil) {
                    for fw in fwItems {
                        let dst = frameworksDir.appendingPathComponent(fw.lastPathComponent)
                        try? fm.removeItem(at: dst)
                        try fm.copyItem(at: fw, to: dst)
                        self.appendLog("Copied \(fw.lastPathComponent) → Frameworks/")
                    }
                }

                let modBundle = modExtract.appendingPathComponent("Bundle", isDirectory: true)
                if let bItems = try? fm.contentsOfDirectory(at: modBundle, includingPropertiesForKeys: nil) {
                    for b in bItems {
                        let dst = appDir.appendingPathComponent(b.lastPathComponent)
                        try? fm.removeItem(at: dst)
                        try fm.copyItem(at: b, to: dst)
                    }
                    self.appendLog("Copied \(bItems.count) bundle resources")
                }

                // Merge Info-additions.plist / Info-merge.plist + TSBundlePreSigned
                let infoURL = appDir.appendingPathComponent("Info.plist")
                try self.patchInfoPlist(at: infoURL, modDir: modExtract, preSigned: opts.preSigned)

                // Optional custom icon PNG
                var iconPath = ""
                if let img = opts.icon, let png = img.pngData() {
                    let iconURL = workDir.appendingPathComponent("custom_icon.png")
                    try png.write(to: iconURL)
                    iconPath = iconURL.path
                }

                // 5. ZSign injection + signing
                await self.setStage(L("Подпись приложения…"), progress: 0.58)
                self.appendLog(opts.certReady ? "Signing with certificate…" : "Ad-hoc signing + Mach-O injection…")
                try self.runSign(
                    appFolder: appDir.path,
                    bundleID: opts.bundleID,
                    displayName: opts.displayName,
                    iconPath: iconPath,
                    p12Path: opts.certReady ? opts.p12 : "",
                    password: opts.certReady ? opts.pw : "",
                    provisionPath: opts.certReady ? opts.prov : "",
                    removeExtensions: opts.removeExt,
                    enableDocuments: opts.fileSharing
                )

                // 6. Pack final IPA
                await self.setStage(L("Упаковка MeowTok.ipa…"), progress: 0.72)
                let tmpOut = workDir.appendingPathComponent(outName)
                self.appendLog("Packing \(outName)…")
                try self.runZip(srcDir: ipaExtract.path, outZip: tmpOut.path, zipLevel: Int32(opts.zipLevel), baseProgress: 0.72, span: 0.26)

                try? fm.removeItem(at: finalURL)
                try fm.moveItem(at: tmpOut, to: finalURL)
                self.appendLog("Saved: \(finalURL.lastPathComponent)")
                return finalURL
            }.value

            progress = 1.0
            stageLabel = L("Готово! IPA сохранён")
            lastBuiltIPA = built
        } catch {
            lastError = error.localizedDescription
            appendLog("ERROR: \(error.localizedDescription)")
        }
    }

    @MainActor
    private func setStage(_ label: String, progress: Double) {
        self.stageLabel = label
        self.progress = progress
    }

    private func patchInfoPlist(at infoURL: URL, modDir: URL, preSigned: Bool) throws {
        let data = try Data(contentsOf: infoURL)
        guard var plist = try PropertyListSerialization.propertyList(from: data, options: .mutableContainersAndLeaves, format: nil) as? [String: Any] else {
            return
        }
        for name in ["Info-additions.plist", "Info-merge.plist"] {
            let addURL = modDir.appendingPathComponent(name)
            guard let addData = try? Data(contentsOf: addURL),
                  let addDict = try? PropertyListSerialization.propertyList(from: addData, options: [], format: nil) as? [String: Any] else { continue }
            plist = Self.deepMerge(base: plist, overlay: addDict)
        }
        if preSigned {
            plist["TSBundlePreSigned"] = true
        }
        let out = try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
        try out.write(to: infoURL, options: .atomic)
    }

    private static func deepMerge(base: [String: Any], overlay: [String: Any]) -> [String: Any] {
        var result = base
        for (k, v) in overlay {
            if let vDict = v as? [String: Any], let bDict = result[k] as? [String: Any] {
                result[k] = deepMerge(base: bDict, overlay: vDict)
            } else if let vArr = v as? [Any], let bArr = result[k] as? [Any], k == "CFBundleURLTypes" {
                result[k] = bArr + vArr
            } else {
                result[k] = v
            }
        }
        return result
    }

    private final class ProgressBox {
        let base: Double
        let span: Double
        weak var engine: MeowPatcherEngine?
        var lastTick: CFAbsoluteTime = 0
        init(base: Double, span: Double, engine: MeowPatcherEngine) {
            self.base = base; self.span = span; self.engine = engine
        }
    }

    private func runUnzip(zipPath: String, outDir: String, baseProgress: Double, span: Double) throws {
        let box = ProgressBox(base: baseProgress, span: span, engine: self)
        let ctx = Unmanaged.passUnretained(box).toOpaque()
        var err = [CChar](repeating: 0, count: 512)
        let cb: MPProgressFn = { done, total, rawCtx in
            guard let rawCtx = rawCtx, total > 0 else { return }
            let b = Unmanaged<ProgressBox>.fromOpaque(rawCtx).takeUnretainedValue()
            let now = CFAbsoluteTimeGetCurrent()
            if now - b.lastTick < 0.08 && done < total { return }
            b.lastTick = now
            let p = b.base + b.span * (Double(done) / Double(total))
            DispatchQueue.main.async { b.engine?.progress = min(p, 0.99) }
        }
        let rc = mp_unzip(zipPath, outDir, cb, ctx, &err, Int32(err.count))
        if rc != 0 {
            throw NSError(domain: "MeowZip", code: Int(rc), userInfo: [NSLocalizedDescriptionKey: String(cString: err)])
        }
    }

    private func runZip(srcDir: String, outZip: String, zipLevel: Int32, baseProgress: Double, span: Double) throws {
        let box = ProgressBox(base: baseProgress, span: span, engine: self)
        let ctx = Unmanaged.passUnretained(box).toOpaque()
        var err = [CChar](repeating: 0, count: 512)
        let cb: MPProgressFn = { done, total, rawCtx in
            guard let rawCtx = rawCtx, total > 0 else { return }
            let b = Unmanaged<ProgressBox>.fromOpaque(rawCtx).takeUnretainedValue()
            let now = CFAbsoluteTimeGetCurrent()
            if now - b.lastTick < 0.08 && done < total { return }
            b.lastTick = now
            let p = b.base + b.span * (Double(done) / Double(total))
            DispatchQueue.main.async { b.engine?.progress = min(p, 0.99) }
        }
        let rc = mp_zip_dir(srcDir, outZip, zipLevel, cb, ctx, &err, Int32(err.count))
        if rc != 0 {
            throw NSError(domain: "MeowZip", code: Int(rc), userInfo: [NSLocalizedDescriptionKey: String(cString: err)])
        }
    }

    private func runSign(appFolder: String, bundleID: String, displayName: String, iconPath: String,
                         p12Path: String, password: String, provisionPath: String,
                         removeExtensions: Bool, enableDocuments: Bool) throws {
        var err = [CChar](repeating: 0, count: 512)
        let rc: Int32 = appFolder.withCString { cApp in
            "@rpath/MeowTok.dylib".withCString { cDylib in
                bundleID.withCString { cBid in
                    displayName.withCString { cName in
                        iconPath.withCString { cIcon in
                            p12Path.withCString { cP12 in
                                password.withCString { cPw in
                                    provisionPath.withCString { cProv in
                                        var opts = MPSignOptions(
                                            appFolder: cApp,
                                            injectDylibPath: cDylib,
                                            bundleID: bundleID.isEmpty ? nil : cBid,
                                            displayName: displayName.isEmpty ? nil : cName,
                                            iconPNGPath: iconPath.isEmpty ? nil : cIcon,
                                            p12Path: p12Path.isEmpty ? nil : cP12,
                                            p12Password: password.isEmpty ? nil : cPw,
                                            provisionPath: provisionPath.isEmpty ? nil : cProv,
                                            removeExtensions: removeExtensions ? 1 : 0,
                                            enableDocuments: enableDocuments ? 1 : 0,
                                            removeUISupportedDevices: 1
                                        )
                                        return mp_sign_bundle(&opts, &err, Int32(err.count))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        if rc != 0 {
            throw NSError(domain: "MeowSign", code: Int(rc), userInfo: [NSLocalizedDescriptionKey: String(cString: err)])
        }
    }
}
