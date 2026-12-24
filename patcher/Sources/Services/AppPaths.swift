// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import Foundation

/// 1.2.2 (owner: «убери штуку то что патчер свою папку создаёт, удали её у тех у кого уже есть»): everything the
/// patcher keeps lives in Library/Application Support/MeowPatcher, which the Files app never shows (file sharing is
/// off in Info.plist). The TikTok IPA and the custom icon are moved over from the old Documents folder once, so
/// nothing is downloaded again; the rest of that folder (built IPAs, the log, Inbox copies) is deleted.
enum AppPaths {
    static let storage: URL = {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
                .appendingPathComponent("Library/Application Support", isDirectory: true)
        var dir = base.appendingPathComponent("MeowPatcher", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        // ~0.5 GB of TikTok and the built IPAs: not for iCloud backups (they are downloaded / rebuilt anyway).
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)
        return dir
    }()

    static let inputDir = storage.appendingPathComponent("Input", isDirectory: true)
    static let builtDir = storage.appendingPathComponent("Built", isDirectory: true)
    static let buildLog = storage.appendingPathComponent("build-log.txt")

    /// Patcher 1.2.1 and older wrote into Documents (shown in «Файлы → На iPhone → MeowPatcher»).
    /// Runs once and preserves `Documents/Inbox` so iOS cold-launch "Open in MeowPatcher" files are never wiped.
    static func migrateFromDocuments() {
        let doneKey = "migrated.documents.v1"
        guard !UserDefaults.standard.bool(forKey: doneKey) else { return }
        let fm = FileManager.default
        guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let items = (try? fm.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil)) ?? []
        let nonInbox = items.filter { $0.lastPathComponent != "Inbox" }
        guard !nonInbox.isEmpty else {
            UserDefaults.standard.set(true, forKey: doneKey)
            return
        }
        try? fm.createDirectory(at: inputDir, withIntermediateDirectories: true)
        let keep: [(String, URL)] = [
            ("Input/TikTok.ipa", inputDir.appendingPathComponent("TikTok.ipa")),
            ("Input/icon.png", inputDir.appendingPathComponent("icon.png")),
            ("build-log.txt", buildLog),
        ]
        for (old, new) in keep {
            let src = docs.appendingPathComponent(old)
            guard fm.fileExists(atPath: src.path), !fm.fileExists(atPath: new.path) else { continue }
            try? fm.moveItem(at: src, to: new)   // same volume: a rename, instant even for 0.5 GB
        }
        // The rest goes: moved into tmp at once, deleted off the main thread.
        let trash = fm.temporaryDirectory.appendingPathComponent(".trash-docs-\(UUID().uuidString)", isDirectory: true)
        try? fm.createDirectory(at: trash, withIntermediateDirectories: true)
        for item in (try? fm.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil)) ?? [] {
            if item.lastPathComponent == "Inbox" { continue }
            if (try? fm.moveItem(at: item, to: trash.appendingPathComponent(item.lastPathComponent))) == nil {
                try? fm.removeItem(at: item)
            }
        }
        UserDefaults.standard.set(true, forKey: doneKey)
        DispatchQueue.global(qos: .utility).async { try? FileManager.default.removeItem(at: trash) }
    }
}
