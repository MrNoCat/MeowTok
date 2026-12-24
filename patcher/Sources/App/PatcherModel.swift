// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import CryptoKit
import Foundation
import SwiftUI
import UIKit

struct InstallRecord: Codable, Equatable {
    let tag: String
    let teamID: String
    let bundleID: String?
    let date: Date
    /// 1.2.5: CLD_BUILD of the installed mod (nil for records of 1.2.4 and older).
    var build: Int? = nil
}

struct TikTokFile: Codable, Equatable {
    let name: String
    let size: Int64
    /// Read from the IPA's own Info.plist at import (nil for files imported by 1.0.4 and earlier until re-read).
    var version: String?
    var bundleID: String?
}

enum BuildMode {
    case install    // sign with the user's certificate, install over itms-services
    case export     // ad-hoc, hand the file to AltStore / SideStore / eSign
    case jailbreak  // ad-hoc per-binary fakesign (entitlements kept), install via AppSync Unified on a jailbreak
}

enum Phase: Equatable {
    case idle
    case downloadingMod(received: Int64, total: Int64)
    case downloadingTikTok(received: Int64, total: Int64)   // IPA from the releases server (~0.5 GB)
    case verifying
    case patching(PatchStage)
    case preparingInstall             // 1.2.0: IPA packed, checking the install server / starting 127.0.0.1
    case waitingForInstaller          // itms-services opened, iOS has not asked for the IPA yet
    case transferring(sent: Int64, total: Int64)
    case installing                   // iOS has the file; the rest happens on the Home Screen
    case exported(URL)
    case failed(String)

    var isBusy: Bool {
        switch self {
        case .idle, .failed, .installing, .exported: return false
        default: return true
        }
    }

    /// 0 = mod download, 1 = patch + sign, 2 = install / export
    var step: Int {
        switch self {
        case .downloadingMod, .downloadingTikTok, .verifying: return 0
        case .patching: return 1
        case .preparingInstall, .waitingForInstaller, .transferring: return 2
        case .installing, .exported: return 3
        case .idle, .failed: return -1
        }
    }

    /// Changes only when the card's content changes (not with byte progress): the Patch screen scrolls
    /// to the progress card on every change.
    var kind: Int {
        switch self {
        case .idle: return -1
        case .failed: return 10
        default: return step
        }
    }
}

@MainActor
final class PatcherModel: ObservableObject {
    @Published var releases: [GHRelease] = []
    @Published var feedError: String?
    @Published var isLoadingFeed = false
    @Published var phase: Phase = .idle
    @Published var mode: BuildMode = .install
    @Published var activeRelease: GHRelease?
    @Published var identity: SigningIdentity?
    @Published var lastInstall: InstallRecord?
    @Published var tiktok: TikTokFile?
    @Published var options: PatchOptions { didSet { saveOptions() } }
    @Published var warnings: [String] = []
    @Published var pendingTeamWarning: GHRelease?
    @Published var language: AppLanguage = L10n.language { didSet { L10n.language = language } }

    /// "Собрать IPA" first asks how the file will be signed: the answer decides whether the widgets and
    /// share extensions stay in (paid certificates, TrollStore) or go (AltStore / SideStore, free Apple ID).
    @Published var pendingExport: GHRelease?
    /// The running job only downloads the TikTok IPA (button in step 1), it is not a build.
    @Published var tiktokOnly = false
    /// 0…1 inside "Упаковка IPA" (byte progress from the packer).
    @Published var packProgress: Double = 0 {
        didSet { if packProgress >= 0.999 && oldValue < 0.999 { watchFinishing() } }
    }
    /// 1.2.1: the step after 100% takes longer than it should (owner: «на "IPA упакован, завершаю" зависает»).
    @Published var finishingSlow = false
    private var finishingWatch: Task<Void, Never>?

    /// Logs a heartbeat every 10 s while the packed IPA is being finished, and says so on screen after 20 s.
    private func watchFinishing() {
        finishingWatch?.cancel()
        finishingSlow = false
        BuildLog.add("packed 100% · \(BuildLog.footprint())")
        finishingWatch = Task { [weak self] in
            var seconds = 0
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                guard let self, !Task.isCancelled, case .patching(.zip) = self.phase else { return }
                seconds += 10
                let state = UIApplication.shared.applicationState == .active ? "active" : "not active"
                BuildLog.add("still finishing \(seconds) s · app \(state) · \(BuildLog.footprint())")
                if seconds >= 20 { withAnimation(.spring()) { self.finishingSlow = true } }
            }
        }
    }
    /// The last answer, reused by "Повторить".
    @Published var exportKeepsExtensions = UserDefaults.standard.bool(forKey: "export.keepExt") {
        didSet { UserDefaults.standard.set(exportKeepsExtensions, forKey: "export.keepExt") }
    }
    /// The build being exported keeps the extensions (shown on the result card).
    @Published var exportedWithExtensions = false
    /// 1.0.17: the result card is the jailbreak build (TrollStore-ready + «через AppSync»), not a plain export.
    @Published var exportedForJailbreak = false
    private var jailbreakBuild: (url: URL, release: GHRelease, version: String)?

    // One app-wide file importer (two .fileImporter modifiers in a hierarchy break each other in SwiftUI).
    enum ImportKind { case tiktok, p12, provision }
    struct PickedFile: Equatable {
        let name: String
        let data: Data
    }
    @Published var importRequest: ImportKind?
    @Published var pendingP12: PickedFile?
    @Published var pendingProvision: PickedFile?
    @Published var importError: String?
    @Published var openTab: Tab?
    private let picker = DocumentPicker()

    private let server = LocalServer()
    private var job: Task<Void, Never>?
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    private var serverIdleStop: Task<Void, Never>?
    private var interruptedGrace: Task<Void, Never>?

    static let inputDir = AppPaths.inputDir
    static let builtDir = AppPaths.builtDir
    static let tiktokURL = inputDir.appendingPathComponent("TikTok.ipa")
    static let tiktokDownloadURL = inputDir.appendingPathComponent("TikTok.downloading")
    static let customIconURL = inputDir.appendingPathComponent("icon.png")
    static let modsDir = (FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        ?? FileManager.default.temporaryDirectory)
        .appendingPathComponent("mods", isDirectory: true)

    init() {
        AppPaths.migrateFromDocuments()
        let d = UserDefaults.standard
        options = PatchOptions(
            bundleID: d.string(forKey: "opt.bundleID") ?? tiktokBundleID,
            displayName: d.string(forKey: "opt.name") ?? "MeowTok",
            icon: {
                switch d.string(forKey: "opt.icon") {
                case "tiktok": return .tiktok
                case "custom" where FileManager.default.fileExists(atPath: Self.customIconURL.path):
                    return .custom(Self.customIconURL)
                default: return .meowtok
                }
            }(),
            removeExtensions: d.object(forKey: "opt.stripExt") as? Bool ?? true)
        identity = CertificateStore.load()
        Self.sweepLeftovers()
        lastInstall = d.data(forKey: "lastInstall").flatMap { try? JSONDecoder().decode(InstallRecord.self, from: $0) }
        if FileManager.default.fileExists(atPath: Self.tiktokURL.path) {
            tiktok = d.data(forKey: "tiktokFile").flatMap { try? JSONDecoder().decode(TikTokFile.self, from: $0) }
            if let t = tiktok, t.version == nil { readTikTokInfo(for: t) }
        }
    }

    // MARK: Derived state

    var latest: GHRelease? { releases.first }

    /// 1.3.2 (owner: «убери возможность откатываться на 5 старых версий, вырежи эту функцию и окно»): the newest
    /// public release, or the beta build the tester picked.
    var selectedRelease: GHRelease? { betaPick ?? latest }

    // MARK: Beta channel

    /// Set after the server accepted the stored token on this launch; nil hides the beta tab.
    @Published var betaRole: BetaRole?
    @Published var betaName: String?
    @Published var betaReleases: [GHRelease] = []
    @Published var betaTokens: [BetaToken] = []
    @Published var betaError: String?
    /// Said once when the server refused a stored token (revoked, other device): it has been forgotten.
    @Published var betaNotice: String?
    @Published var betaLoading = false
    /// A beta build chosen for the next patch (instead of the public release).
    @Published var betaPick: GHRelease?
    /// The token the owner just created: shown once.
    /// Why a signed-in account has no beta when it can do something about it (verify in MeowTok).
    @Published var betaHint: String?

    var visibleTabs: [Tab] { betaRole == nil ? [.patch, .signing, .settings] : [.patch, .signing, .settings, .beta] }

    /// Checked on every launch and after signing in (owner: «каждый заход в патчер проверяет, есть ли у тебя саппорт»):
    /// the beta appears only if the server accepts this account (or the owner's token) right now.
    func checkBeta() async {
        guard !AccountAPI.isGitHubOnly else { return }
        guard let t = BetaAccess.credential else { return withAnimation(.spring()) { dropBeta() } }
        do {
            let (role, name) = try await BetaAccess.auth(t)
            withAnimation(.spring()) {
                betaRole = role
                betaName = name
            }
            betaError = nil
            await refreshBeta()
        } catch let e as BetaError where e == .tokensOff && !t.hasPrefix("session:") {
            // An old tester token on this phone: forget it and try the account.
            BetaAccess.clearToken()
            await checkBeta()
        } catch {
            handleBeta(error)
        }
    }

    private func dropBeta() {
        betaRole = nil
        betaName = nil
        betaReleases = []
        betaTokens = []
        betaPick = nil
    }

    /// A refused token is forgotten (and said so); a network error keeps it for the next launch.
    private func handleBeta(_ error: Error) {
        if let e = error as? BetaError, e.noAccess {
            withAnimation(.spring()) { dropBeta() }
            betaHint = e == .verifyRequired ? e.localizedDescription : nil
            return
        }
        if let e = error as? BetaError, e.dropsToken {
            BetaAccess.clearToken()
            withAnimation(.spring()) { dropBeta() }
            betaNotice = e.localizedDescription
        } else {
            if betaRole == nil { dropBeta() }
            betaError = error.localizedDescription
        }
    }

    func refreshBeta() async {
        guard let t = BetaAccess.credential, let role = betaRole else { return }
        betaLoading = true
        defer { betaLoading = false }
        do {
            betaReleases = try await BetaAccess.releases(t)
            if role == .admin {
                versionLog = (try? await BetaAccess.versionLog(t)) ?? versionLog
                if let s = try? await BetaAccess.schedule(t) {
                    betaSchedule = s.schedule
                    scheduleLog = s.log ?? []
                }
            }
            betaError = nil
            if let p = betaPick { betaPick = betaReleases.first { $0.tagName == p.tagName } }
        } catch {
            handleBeta(error)
        }
    }

    func pickBeta(_ r: GHRelease) {
        Haptics.selection()
        betaPick = r
        openTab = .patch
    }

    func clearBetaPick() {
        Haptics.selection()
        withAnimation(.spring()) { betaPick = nil }
    }

    /// Already in the public feed (moved by the owner).
    func isPublic(_ r: GHRelease) -> Bool { r.promoted == true || releases.contains { $0.tagName == r.tagName } }

    /// The beta release being moved into the public feed right now (its row shows a spinner).
    @Published var promotingTag: String?

    // MARK: Scheduled release + public numbering (1.2.5)

    @Published var betaSchedule: [BetaAccess.ScheduleEntry] = []
    @Published var scheduleLog: [BetaAccess.ScheduleLogEntry] = []

    func scheduled(_ r: GHRelease) -> BetaAccess.ScheduleEntry? { betaSchedule.first { $0.tag == r.tagName } }

    /// The public feed has its own numbers (owner: «релиз 3.0, бета дошла до 3.4, а в релиз выходит 3.1»): the next
    /// public version is the newest public one with the minor part raised (3.0 → 3.1, 2.0.1 → 2.1), whatever the betas say.
    var nextPublicVersion: String? {
        let shown = releases.map { $0.displayVersion.flatMap { $0.isEmpty ? nil : $0 } ?? $0.baseVersion }
        guard let top = shown.max(by: { VersionOrder.isNewer($1, than: $0) }) else { return nil }
        let parts = top.split(separator: ".").compactMap { Int($0) }
        guard let major = parts.first else { return nil }
        return "\(major).\(parts.count > 1 ? parts[1] + 1 : 1)"
    }

    @discardableResult
    func scheduleRelease(_ r: GHRelease, at date: Date, edit: BetaAccess.PromoteEdit?) async -> Bool {
        guard let t = BetaAccess.credential, promotingTag == nil else { return false }
        promotingTag = r.tagName
        defer { promotingTag = nil }
        do {
            try await BetaAccess.schedule(tag: r.tagName, at: date, edit: edit, t)
            Haptics.success()
            await refreshBeta()
            return true
        } catch {
            Haptics.error()
            handleBeta(error)
            return false
        }
    }

    func cancelSchedule(_ e: BetaAccess.ScheduleEntry) async {
        guard let t = BetaAccess.credential else { return }
        do {
            try await BetaAccess.cancelSchedule(id: e.id, t)
            Haptics.warning()
            await refreshBeta()
        } catch {
            Haptics.error()
            handleBeta(error)
        }
    }

    @discardableResult
    func promote(_ r: GHRelease, edit: BetaAccess.PromoteEdit? = nil) async -> Bool {
        guard let t = BetaAccess.credential, promotingTag == nil else { return false }
        promotingTag = r.tagName
        defer { promotingTag = nil }
        do {
            try await BetaAccess.promote(tag: r.tagName, edit: edit, t)
            Haptics.success()
            await refresh()
            await refreshBeta()
            return true
        } catch {
            Haptics.error()
            handleBeta(error)
            return false
        }
    }

    // MARK: Changelog for «В открытый патчер» (1.2.0)

    /// Beta builds from `start` up to `target` (both included), oldest first — every version is tested in the beta,
    /// so the public changelog may cover several of them.
    func betaRange(from start: GHRelease, to target: GHRelease) -> [GHRelease] {
        let chrono = betaReleases.reversed()   // betaReleases is newest first
        guard let i = chrono.firstIndex(where: { $0.tagName == start.tagName }),
              let j = chrono.firstIndex(where: { $0.tagName == target.tagName }) else { return [target] }
        return Array(chrono[min(i, j)...max(i, j)])
    }

    /// The changelog of several betas as one list per language: newest version's lines first, repeated lines once.
    func composeNotes(_ range: [GHRelease]) -> [String: String] {
        var out: [String: String] = [:]
        for lang in ["ru", "en", "uk", "be"] {
            var seen = Set<String>()
            var lines: [String] = []
            for r in range.reversed() {
                let text = lang == "ru" ? r.notes : (r.notesI18n?[lang] ?? "")
                for raw in text.split(separator: "\n") {
                    let l = raw.trimmingCharacters(in: .whitespaces)
                    guard !l.isEmpty, seen.insert(l.lowercased()).inserted else { continue }
                    lines.append(l)
                }
            }
            if !lines.isEmpty { out[lang] = lines.joined(separator: "\n") }
        }
        // A translation that misses a beta's lines would say less than the Russian original: leave it out
        // (the patcher then shows Russian) rather than show a shorter list.
        let complete = range.allSatisfy { r in r.notes.isEmpty || r.notesI18n != nil }
        if !complete { out = out.filter { $0.key == "ru" } }
        return out
    }

    // MARK: Version deactivation (1.2.0, owner only)

    @Published var versionStatus: VersionStatus = .empty
    @Published var versionLog: [BetaAccess.VersionLogEntry] = []
    /// The version whose switch is being sent right now (its row shows a spinner).
    @Published var versionBusy: String?

    func refreshVersionStatus() async {
        if let s = try? await VersionStatus.fetch() { versionStatus = s }
    }

    func isRevoked(_ r: GHRelease) -> Bool { versionStatus.revoked[r.statusVersion] != nil }

    /// Every mod version the owner can switch: public and beta, one row per version the mod reports.
    var switchableVersions: [(version: String, release: GHRelease)] {
        var seen = Set<String>()
        var out: [(String, GHRelease)] = []
        for r in (releases + betaReleases).sorted(by: { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }) {
            let v = r.statusVersion
            guard seen.insert(v).inserted else { continue }
            out.append((v, r))
        }
        for v in versionStatus.revoked.keys.sorted() where !seen.contains(v) {
            if let any = releases.first ?? betaReleases.first { out.append((v, any)) }
        }
        return out.map { (version: $0.0, release: $0.1) }
    }

    func setRevoked(_ version: String, _ revoked: Bool) async {
        guard let t = BetaAccess.credential, versionBusy == nil else { return }
        versionBusy = version
        defer { versionBusy = nil }
        do {
            try await BetaAccess.setVersionStatus(version, revoked: revoked, t)
            revoked ? Haptics.warning() : Haptics.success()
            await refreshVersionStatus()
            versionLog = (try? await BetaAccess.versionLog(t)) ?? versionLog
        } catch {
            Haptics.error()
            handleBeta(error)
        }
    }

    /// 1.2.5 (owner: «выпустил релиз 3.0, на бете прошёл до 3.4, а в релиз обнова выходит как 3.1»): the public number
    /// is the owner's own and may be lower than a beta's, so «newer» is decided by the build (CLD_BUILD, "mod_build")
    /// when both sides have it. A tester on beta 3.4 (build 127) is not offered public 3.1 made from that same build.
    var updateAvailable: Bool {
        guard let latest, let last = lastInstall, latest.tagName != last.tag else { return false }
        if let new = latest.modBuild, let have = last.build { return new > have }
        return VersionOrder.isNewer(latest.version, than: versionOf(tag: last.tag))
    }

    /// A newer MeowPatcher in the latest release than this running build.
    var patcherUpdate: GHRelease? {
        let mine = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        guard let latest = releases.first, let pv = latest.patcherVersion, VersionOrder.isNewer(pv, than: mine) else { return nil }
        return latest
    }

    var keepsTikTokID: Bool { options.bundleID == tiktokBundleID }

    /// Extracts version from a TikTok IPA asset filename like "TikTok-48.1.0.ipa".
    private func versionFromAssetName(_ name: String?) -> String? {
        guard let name else { return nil }
        let re = try? NSRegularExpression(pattern: "(\\d+\\.\\d+(?:\\.\\d+)?)")
        guard let m = re?.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)),
              let r = Range(m.range(at: 1), in: name) else { return nil }
        return String(name[r])
    }

    /// TikTok version the selected mod / server IPA targets.
    var modTarget: String {
        versionFromAssetName(tiktokAsset?.name) ?? selectedRelease?.tiktokVersion ?? "48.1.0"
    }

    /// True when the user picked a local decrypted TikTok.ipa via Files.
    var hasLocalTikTok: Bool {
        tiktok != nil && FileManager.default.fileExists(atPath: Self.tiktokURL.path)
    }

    /// Finds TikTok*.ipa in the selected release, or automatically falls back to the latest TikTok*.ipa
    /// published in any release of the repository.
    func resolvedTikTokAsset(for release: GHRelease?) -> GHAsset? {
        release?.tiktokIPA ?? ReleaseFeed.latestTikTokIPA
    }

    /// Why "Собрать и установить" can't run right now (nil = ready).
    var installBlocker: String? {
        if selectedRelease == nil { return T("Нет релиза мода") }
        if resolvedTikTokAsset(for: selectedRelease) == nil && !hasLocalTikTok { return T("Сначала выбери расшифрованный TikTok.ipa") }
        guard let identity else { return T("Добавь сертификат во вкладке «Сертификат»") }
        if identity.isExpired { return T("Профиль истёк — импортируй новый") }
        return nil
    }

    var exportBlocker: String? {
        if selectedRelease == nil { return T("Нет релиза мода") }
        if resolvedTikTokAsset(for: selectedRelease) == nil && !hasLocalTikTok { return T("Сначала выбери расшифрованный TikTok.ipa") }
        return nil
    }

    /// "Собрать и установить (джейлбрейк)" needs no certificate — same checks as an export.
    var jailbreakBlocker: String? { exportBlocker }

    /// The server has a TikTok IPA for the selected mod (in this release or any release of the repo).
    var tiktokAsset: GHAsset? { resolvedTikTokAsset(for: selectedRelease) }

    /// Either the server's TikTok or a user-picked local TikTok.ipa is ready on this iPhone.
    var hasTikTokForSelected: Bool {
        if hasUserPickedLocalTikTok { return true }
        if let r = selectedRelease, let a = resolvedTikTokAsset(for: r) {
            return hasServerTikTok(for: r, asset: a)
        }
        return hasLocalTikTok
    }

    private var hasUserPickedLocalTikTok: Bool {
        hasLocalTikTok && !UserDefaults.standard.bool(forKey: "tiktokServer")
    }

    /// The same tag, or the same build under another number (a public release made from a beta keeps its CLD_BUILD).
    func isInstalled(_ r: GHRelease) -> Bool {
        guard let last = lastInstall else { return false }
        if last.tag == r.tagName { return true }
        if let b = last.build, let rb = r.modBuild { return b == rb }
        return false
    }

    private func versionOf(tag: String) -> String { tag.hasPrefix("v") ? String(tag.dropFirst()) : tag }

    // MARK: Feed

    @Published var updateCheckResult: String?

    /// "Найти новую версию": re-reads the server and says plainly what changed.
    func checkForUpdates() async {
        Haptics.tap()
        let before = latest?.tagName
        await refresh()
        if let err = feedError, releases.isEmpty {
            updateCheckResult = err
            Haptics.error()
            return
        }
        guard let now = latest else { return }
        if let upd = patcherUpdate {
            updateCheckResult = T("Есть новый MeowPatcher %@ — баннер вверху.", upd.patcherVersion ?? "")
        } else if now.tagName != before && before != nil {
            updateCheckResult = T("Вышла новая версия: %@. Нажми «Собрать и установить».", now.title)
        } else if updateAvailable {
            updateCheckResult = T("Доступна %@ — новее установленной.", now.title)
        } else {
            updateCheckResult = T("Новых версий нет: %@ — последняя.", now.title)
        }
        Haptics.success()
    }

    func refresh() async {
        isLoadingFeed = true
        defer { isLoadingFeed = false }
        do {
            async let status: Void = refreshVersionStatus()
            releases = try await ReleaseFeed.fetch()
            await status
            feedError = releases.isEmpty ? T("В %@ пока нет релизов мода.", ReleaseSource.slug) : nil
            UpdateNotifier.markSeen(releases)
        } catch {
            feedError = error.localizedDescription
        }
    }

    // MARK: Inputs

    func requestImport(_ kind: ImportKind) {
        Haptics.selection()
        importError = nil
        importRequest = kind
        picker.present(onPick: { [weak self] url in
            Task { @MainActor in
                self?.importRequest = nil
                self?.handleIncoming(url, expected: kind)
            }
        }, onCancel: { [weak self] in
            Task { @MainActor in self?.importRequest = nil }
        })
    }

    /// Picked in the app (`expected` set) or opened via Share / "Open in" (`expected` nil).
    /// The kind is decided by content, not by the extension or UTType.
    func handleIncoming(_ url: URL, expected: ImportKind?) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        // Picker copies (tmp/…-Inbox) and "Open in" copies (Documents/Inbox) are ours to delete.
        let ownCopy = url.path.contains("/Documents/Inbox/") || url.path.hasPrefix(FileManager.default.temporaryDirectory.path)
            || url.path.contains("-Inbox/")
        var handedOff = false
        defer { if ownCopy && !handedOff { try? FileManager.default.removeItem(at: url) } }
        do {
            switch Self.sniff(url) ?? expected {
            case .tiktok:
                guard !phase.isBusy && !patchWorkerActive && !importingTikTok else {
                    throw PatchError.failed(T("Подожди завершения предыдущей сборки…"))
                }
                importingTikTok = true
                let fileName = url.lastPathComponent
                let dest = Self.tiktokURL
                let dir = Self.inputDir
                let needsScope = url.startAccessingSecurityScopedResource()
                handedOff = true
                Task { [weak self] in
                    defer { self?.importingTikTok = false }
                    do {
                        let file: TikTokFile = try await Task.detached(priority: .userInitiated) {
                            defer {
                                if needsScope { url.stopAccessingSecurityScopedResource() }
                                if ownCopy { try? FileManager.default.removeItem(at: url) }
                            }
                            let fm = FileManager.default
                            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                            if fm.fileExists(atPath: dest.path) {
                                try fm.removeItem(at: dest)
                            }
                            if ownCopy {
                                if (try? fm.moveItem(at: url, to: dest)) == nil {
                                    try fm.copyItem(at: url, to: dest)
                                }
                            } else {
                                try fm.copyItem(at: url, to: dest)
                            }
                            let size = (try? fm.attributesOfItem(atPath: dest.path)[.size] as? Int64) ?? 0
                            let info = IPAInfo.read(dest, fileName: fileName)
                            return TikTokFile(name: fileName, size: size, version: info.version, bundleID: info.bundleID)
                        }.value
                        guard let self else { return }
                        self.tiktok = file
                        UserDefaults.standard.set(try? JSONEncoder().encode(file), forKey: "tiktokFile")
                        UserDefaults.standard.removeObject(forKey: "tiktokServer")
                        self.openTab = .patch
                        self.importError = nil
                        Haptics.success()
                    } catch {
                        self?.importError = error.localizedDescription
                        Haptics.error()
                    }
                }
                return
            case .p12:
                let fsz = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
                guard fsz > 0 && fsz <= 2 * 1024 * 1024 else {
                    throw PatchError.failed(T("Файл сертификата слишком большой или пустой."))
                }
                pendingP12 = PickedFile(name: url.lastPathComponent, data: try Data(contentsOf: url))
                openTab = .signing
                Haptics.success()
            case .provision:
                let fsz = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
                guard fsz > 0 && fsz <= 2 * 1024 * 1024 else {
                    throw PatchError.failed(T("Файл профиля слишком большой или пустой."))
                }
                let data = try Data(contentsOf: url)
                _ = try ProvisionInfo.parse(data)
                pendingProvision = PickedFile(name: url.lastPathComponent, data: data)
                openTab = .signing
                Haptics.success()
            case nil:
                throw PatchError.failed(T("Не понимаю этот файл (%@). Нужен .p12 или .mobileprovision.", url.lastPathComponent))
            }
            importError = nil
        } catch {
            Haptics.error()
            importError = error.localizedDescription
        }
    }

    private static func sniff(_ url: URL) -> ImportKind? {
        switch url.pathExtension.lowercased() {
        case "ipa": return .tiktok
        case "p12", "pfx": return .p12
        case "mobileprovision", "provisionprofile": return .provision
        default: break
        }
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        let head = (try? h.read(upToCount: 64 * 1024)) ?? Data()
        if head.starts(with: [0x50, 0x4B, 0x03, 0x04]) { return .tiktok }
        guard head.first == 0x30 else { return nil }  // both are DER; a profile carries an XML plist inside
        return head.range(of: Data("<?xml".utf8)) != nil ? .provision : .p12
    }

    /// For an IPA imported before the version was recorded: read it now, once.
    private func readTikTokInfo(for file: TikTokFile) {
        Task.detached(priority: .utility) {
            let info = IPAInfo.read(Self.tiktokURL, fileName: file.name)
            await MainActor.run { [weak self] in
                guard let self, self.tiktok?.name == file.name else { return }
                var f = file
                f.version = info.version
                f.bundleID = info.bundleID
                self.tiktok = f
                UserDefaults.standard.set(try? JSONEncoder().encode(f), forKey: "tiktokFile")
            }
        }
    }

    /// 1.3.0: «Хранить скачанный TikTok» (on by default): off = the IPA is deleted after each build.
    @Published var keepTikTok = UserDefaults.standard.object(forKey: "keep.tiktok") as? Bool ?? true {
        didSet { UserDefaults.standard.set(keepTikTok, forKey: "keep.tiktok") }
    }

    /// What «Очистить скачанное» frees: the TikTok IPA and the downloaded mod packages.
    func downloadedSize() -> Int64 {
        let fm = FileManager.default
        var total: Int64 = 0
        for dir in [Self.inputDir, Self.modsDir] {
            guard let e = fm.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey]) else { continue }
            for case let u as URL in e {
                if u.lastPathComponent == "icon.png" { continue }
                total += Int64((try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            }
        }
        return total
    }

    func clearDownloads() {
        guard !phase.isBusy && !patchWorkerActive && !importingTikTok else { return }
        removeTikTok()
        try? FileManager.default.removeItem(at: Self.tiktokDownloadURL)
        try? FileManager.default.removeItem(at: Self.modsDir)
        Haptics.success()
    }

    /// Free space on the phone (what iOS would give an app for important data), nil if unknown.
    func freeSpace() -> Int64? {
        let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return v?.volumeAvailableCapacityForImportantUsage
    }

    /// 1.3.3 (owner's TrollStore log 27.11: ldid «target.sputn(data, writ) == writ» → 175): TrollStore copies the IPA,
    /// unpacks it and writes a re-signed copy of the 900 MB binary; a write that runs out of space is that assert.
    static let trollStoreNeeds: Int64 = 3_000_000_000

    private func dropTikTokIfNotKept() {
        if !keepTikTok { removeTikTok() }
    }

    func removeTikTok() {
        try? FileManager.default.removeItem(at: Self.tiktokURL)
        tiktok = nil
        UserDefaults.standard.removeObject(forKey: "tiktokFile")
    }

    func setCustomIcon(_ data: Data) throws {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else {
            throw PatchError.failed(T("Не удалось прочитать картинку."))
        }
        // Square-crop and render a 1024² opaque PNG: iOS icons must be square and without alpha.
        let side = min(image.size.width, image.size.height)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        let out = UIGraphicsImageRenderer(size: CGSize(width: 1024, height: 1024), format: fmt).pngData { ctx in
            UIColor.black.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
            let scale = 1024 / side
            let w = image.size.width * scale, h = image.size.height * scale
            image.draw(in: CGRect(x: (1024 - w) / 2, y: (1024 - h) / 2, width: w, height: h))
        }
        try FileManager.default.createDirectory(at: Self.inputDir, withIntermediateDirectories: true)
        try out.write(to: Self.customIconURL, options: .atomic)
        options.icon = .custom(Self.customIconURL)
    }

    private func saveOptions() {
        let d = UserDefaults.standard
        d.set(options.bundleID, forKey: "opt.bundleID")
        d.set(options.displayName, forKey: "opt.name")
        switch options.icon {
        case .meowtok: d.set("meowtok", forKey: "opt.icon")
        case .tiktok: d.set("tiktok", forKey: "opt.icon")
        case .custom: d.set("custom", forKey: "opt.icon")
        }
        d.set(options.removeExtensions, forKey: "opt.stripExt")
    }

    // MARK: Certificates

    func importCertificate(p12: Data, password: String, provision: Data) throws {
        identity = try CertificateStore.save(p12: p12, password: password, provision: provision)
        Haptics.success()
    }

    func removeCertificate() {
        CertificateStore.remove()
        identity = nil
        Haptics.warning()
    }

    // MARK: Build pipeline

    /// Entry point from the UI. Warns first if the previous install was signed by another team:
    /// iOS refuses to update an app in place across teams, so data could only be kept with the old cert.
    /// An export first asks how the IPA will be signed (`askMethod`); "Повторить" reuses the last answer.
    func requestBuild(_ mode: BuildMode, release: GHRelease? = nil, askMethod: Bool = true) {
        guard !phase.isBusy, let r = release ?? selectedRelease else { return }
        let blocker: String? = mode == .install ? installBlocker : (mode == .jailbreak ? jailbreakBlocker : exportBlocker)
        if let why = blocker {
            fail(why)
            return
        }
        if mode == .export && askMethod {
            Haptics.selection()
            pendingExport = r
            return
        }
        if mode == .install, let last = lastInstall, let identity, last.teamID != identity.provision.teamID,
           (last.bundleID ?? tiktokBundleID) == options.bundleID {
            self.mode = mode
            pendingTeamWarning = r
            Haptics.warning()
            return
        }
        start(mode, r)
    }

    /// Answer from the "how will you sign it" sheet.
    func confirmExport(keepExtensions: Bool) {
        guard let r = pendingExport else { return }
        pendingExport = nil
        exportKeepsExtensions = keepExtensions
        start(.export, r)
    }

    /// "Собрать и установить (джейлбрейк)": fakesign the app per binary with ad-hoc signatures that keep
    /// each binary's own entitlements (the same thing the owner's ldid -e / ldid -S<ents> script does), then
    /// install it over itms-services. Such a signature is not from Apple; the install only goes through on a
    /// jailbroken device with AppSync Unified (which lets installd accept it). This is NOT TrollStore — it is
    /// the path that works when TrollStore's whole-bundle `ldid -s` cannot finish on the ~900 MB binary (175).
    func requestJailbreak(release: GHRelease? = nil) {
        guard !phase.isBusy, let r = release ?? selectedRelease else { return }
        if let why = jailbreakBlocker { fail(why); return }
        Haptics.tap()
        start(.jailbreak, r)
    }

    func confirmTeamChange(_ r: GHRelease) {
        pendingTeamWarning = nil
        start(.install, r)
    }

    private var runGen: Int = 0
    private var patchWorkerActive = false
    private var importingTikTok = false

    /// Strict single-path-component sanitizer preventing CWE-22 path traversal from untrusted release JSON.
    private static func safePathToken(_ raw: String, fallback: String) -> String {
        let filtered = String(raw.unicodeScalars.map { sc -> Character in
            let v = sc.value
            let ok = (v >= 48 && v <= 57) || (v >= 65 && v <= 90) || (v >= 97 && v <= 122) || v == 45 || v == 46 || v == 95
            return ok ? Character(sc) : "_"
        }).trimmingCharacters(in: CharacterSet(charactersIn: "."))
        if filtered.isEmpty || filtered.contains("..") { return fallback }
        return String(filtered.prefix(80))
    }

    private static func safeChildURL(in base: URL, name: String, isDirectory: Bool = false) throws -> URL {
        let resolved = base.appendingPathComponent(name, isDirectory: isDirectory).standardizedFileURL
        let basePath = base.standardizedFileURL.path
        let prefix = basePath.hasSuffix("/") ? basePath : (basePath + "/")
        guard resolved.path.hasPrefix(prefix) else {
            throw PatchError.failed(T("Некорректное имя файла в релизе."))
        }
        return resolved
    }

    func cancel() {
        runGen &+= 1
        finishingWatch?.cancel()
        finishingSlow = false
        BuildLog.stopMainThreadWatch()
        job?.cancel()
        job = nil
        tiktokOnly = false
        try? FileManager.default.removeItem(at: Self.tiktokDownloadURL)
        interruptedGrace?.cancel()
        stopServer()
        UIApplication.shared.isIdleTimerDisabled = false
        phase = .idle
        endBackgroundWork()
    }

    /// Where "Сохранить в…" put the last exported IPA (folder name shown under the button).
    @Published var savedExportTo: String?

    func saveExport(_ file: URL) {
        Haptics.selection()
        picker.export(file, onPick: { [weak self] dest in
            Task { @MainActor in
                self?.savedExportTo = dest.deletingLastPathComponent().lastPathComponent
                Haptics.success()
            }
        }, onCancel: {})
    }

    func dismissResult() {
        savedExportTo = nil
        switch phase {
        case .failed, .exported, .installing: withAnimation(.spring()) { phase = .idle }
        default: break
        }
    }

    /// "Скачать TikTok": only the IPA, no build.
    func downloadTikTokOnly() {
        guard !phase.isBusy, !patchWorkerActive, !importingTikTok, let r = selectedRelease, let a = resolvedTikTokAsset(for: r) else { return }
        Haptics.tap()
        BuildLog.begin("download TikTok \(r.tiktokVersion ?? "?")")
        runGen &+= 1
        let myGen = runGen
        tiktokOnly = true
        activeRelease = r
        warnings = []
        job = Task { [weak self] in
            guard let self else { return }
            beginBackgroundWork()
            UIApplication.shared.isIdleTimerDisabled = true
            defer { if myGen == self.runGen { UIApplication.shared.isIdleTimerDisabled = false } }
            do {
                try await fetchTikTok(r, a)
                if myGen == self.runGen {
                    withAnimation(.spring()) { phase = .idle }
                    tiktokOnly = false
                    Haptics.success()
                }
            } catch is CancellationError {
                if myGen == self.runGen {
                    try? FileManager.default.removeItem(at: Self.tiktokDownloadURL)
                    phase = .idle
                    tiktokOnly = false
                }
            } catch {
                if myGen == self.runGen {
                    try? FileManager.default.removeItem(at: Self.tiktokDownloadURL)
                    fail(error.localizedDescription)
                }
            }
            if myGen == self.runGen { endBackgroundWork() }
        }
    }

    /// "Повторить" on the failure card: the same job again (a download or a build).
    func retry(_ r: GHRelease) {
        if tiktokOnly { downloadTikTokOnly() } else { requestBuild(mode, release: r, askMethod: false) }
    }

    /// The local TikTok IPA is the server's file for this release (same name and TikTok version).
    private func hasServerTikTok(for release: GHRelease, asset: GHAsset) -> Bool {
        guard let t = tiktok, FileManager.default.fileExists(atPath: Self.tiktokURL.path) else { return false }
        if t.name != asset.name { return false }
        if let want = versionFromAssetName(asset.name) ?? release.tiktokVersion, let have = t.version, want != have { return false }
        return true
    }

    /// 1.2.5 (owner: «если человеку отзываю токен беты, то скачанная бета у него перестаёт работать»): a build from the
    /// beta feed carries the SHA-256 of the tester's token (Info.plist MeowTokBetaTicket); the mod asks the server about
    /// it and switches itself off once the token is revoked. The owner's own builds carry none.
    private func betaTicket(for release: GHRelease) -> String? {
        guard betaRole == .tester, let pkg = release.modPackage, BetaAccess.isBetaURL(pkg.browserDownloadUrl),
              let token = BetaAccess.token, !token.hasPrefix("session:") else { return nil }
        return SHA256.hash(data: Data(token.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Moves a (big) folder aside at once and deletes it on a background queue, so nothing waits for it.
    nonisolated static func discardInBackground(_ dir: URL) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: dir.path) else { return }
        let trash = dir.deletingLastPathComponent().appendingPathComponent(".trash-\(UUID().uuidString)", isDirectory: true)
        let target = (try? fm.moveItem(at: dir, to: trash)) != nil ? trash : dir
        DispatchQueue.global(qos: .utility).async { try? FileManager.default.removeItem(at: target) }
    }

    /// Leftovers of a build or signing session the app was killed in the middle of (tmp/.trash-*, sign-*, work-*).
    nonisolated static func sweepLeftovers() {
        DispatchQueue.global(qos: .utility).async {
            let fm = FileManager.default
            for u in (try? fm.contentsOfDirectory(at: fm.temporaryDirectory, includingPropertiesForKeys: nil)) ?? [] {
                let name = u.lastPathComponent
                if name.hasPrefix(".trash-") || name.hasPrefix("sign-") || name.hasPrefix("work-") {
                    try? fm.removeItem(at: u)
                }
            }
        }
    }

    /// Downloads the TikTok IPA from the releases server into the patcher's own storage (checksum from the feed).
    private func fetchTikTok(_ release: GHRelease, _ asset: GHAsset) async throws {
        let fm = FileManager.default
        try FileChecks.ensureSpace(forPatching: asset.size)
        try fm.createDirectory(at: Self.inputDir, withIntermediateDirectories: true)
        let tmp = Self.tiktokDownloadURL
        try? fm.removeItem(at: tmp)
        phase = .downloadingTikTok(received: 0, total: asset.size)
        _ = try await Downloader().download(asset.browserDownloadUrl, to: tmp) { got, total in
            Task { @MainActor [weak self] in
                guard let self, case .downloadingTikTok = self.phase else { return }
                self.phase = .downloadingTikTok(received: got, total: total > 0 ? total : asset.size)
            }
        }
        try Task.checkCancellation()
        if let expected = release.expectedSHA256(of: asset) {
            phase = .verifying
            if try await Self.hash(tmp) != expected {
                try? fm.removeItem(at: tmp)
                throw PatchError.failed(T("Контрольная сумма TikTok IPA не совпала — файл повреждён при загрузке. Скачай заново."))
            }
        }
        try? fm.removeItem(at: Self.tiktokURL)
        try fm.moveItem(at: tmp, to: Self.tiktokURL)
        let name = asset.name
        let info = await Task.detached(priority: .userInitiated) { IPAInfo.read(Self.tiktokURL, fileName: name) }.value
        let file = TikTokFile(name: name, size: asset.size, version: info.version, bundleID: info.bundleID)
        withAnimation(.spring()) { tiktok = file }
        UserDefaults.standard.set(try? JSONEncoder().encode(file), forKey: "tiktokFile")
        UserDefaults.standard.set(true, forKey: "tiktokServer")
    }

    private func start(_ mode: BuildMode, _ release: GHRelease) {
        guard !patchWorkerActive && !importingTikTok else {
            fail(T("Подожди завершения предыдущей сборки…"))
            return
        }
        Haptics.tap()
        BuildLog.begin("build \(release.tagName) (\(mode))")
        BuildLog.watchMainThread()
        tiktokOnly = false
        self.mode = mode
        activeRelease = release
        warnings = []
        job = Task { [weak self] in await self?.run(mode, release) }
    }

    private func run(_ mode: BuildMode, _ release: GHRelease) async {
        guard let asset = release.modPackage else { return fail(T("В релизе нет пакета мода.")) }
        runGen &+= 1
        let myGen = runGen
        beginBackgroundWork()
        UIApplication.shared.isIdleTimerDisabled = true
        defer { if myGen == runGen && !server.isRunning { UIApplication.shared.isIdleTimerDisabled = false } }

        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("work-\(UUID().uuidString)", isDirectory: true)
        var outputURL: URL?
        do {
            // 0. Honor a user-picked local TikTok.ipa; otherwise auto-download from server if missing/stale.
            if !hasUserPickedLocalTikTok {
                if let a = resolvedTikTokAsset(for: release) {
                    if !hasServerTikTok(for: release, asset: a) { try await fetchTikTok(release, a) }
                } else if !hasLocalTikTok {
                    throw PatchError.failed(T("Сначала выбери расшифрованный TikTok.ipa"))
                }
            }
            BuildLog.add("TikTok \(tiktok?.version ?? "?") ready")
            try Task.checkCancellation()
            // 1. Mod package (a few MB): cached per release, verified, unpacked.
            let modDir = try await prepareMod(release, asset)
            try Task.checkCancellation()

            // 2. Patch + sign on the device. Credentials live on disk only for this call.
            let tiktokSize = tiktok?.size ?? 0
            // Only the newest build is kept: each one is ~0.5 GB.
            (try? fm.contentsOfDirectory(at: Self.builtDir, includingPropertiesForKeys: nil))?
                .filter { $0.pathExtension == "ipa" }.forEach { try? fm.removeItem(at: $0) }
            // A cert install stores the IPA uncompressed (bigger, much faster to pack): more room. 1.0.15: the
            // jailbreak build is compressed — TrollStore copies AND unpacks it, a stored 1.3 GB file left too little room.
            try FileChecks.ensureSpace(forPatching: tiktokSize, stored: mode == .install)
            packProgress = 0
            withAnimation(.spring()) { phase = .patching(.unzip) }
            // Jailbreak and export both sign ad-hoc (no certificate); the ad-hoc path keeps each binary's own
            // entitlements (see ZSignBridge), which is what makes the fakesigned app usable with AppSync.
            let creds = mode == .install ? try CertificateStore.materialize() : nil
            defer { creds?.wipe() }
            try fm.createDirectory(at: Self.builtDir, withIntermediateDirectories: true)
            var opts = options
            if mode == .install, let prov = identity?.provision, !prov.allows(bundleID: opts.bundleID) {
                let pat = prov.appIDPattern
                if !pat.contains("*") && !pat.isEmpty {
                    BuildLog.add("profile is explicit (\(pat)); overriding bundle ID from \(opts.bundleID)")
                    opts.bundleID = pat
                } else {
                    throw SigningError.bundleNotAllowed(pat, opts.bundleID)
                }
            }
            if mode == .export { opts.removeExtensions = !exportKeepsExtensions }
            exportedWithExtensions = !opts.removeExtensions
            let safeName = Self.safePathToken(options.displayName.isEmpty ? "MeowTok" : options.displayName, fallback: "MeowTok")
            let safeVer = Self.safePathToken(release.version, fallback: "build")
            let suffix = mode == .export ? (opts.removeExtensions ? "-unsigned" : "-unsigned-ext") : mode == .jailbreak ? "-jailbreak" : ""
            let output = try Self.safeChildURL(in: Self.builtDir, name: "\(safeName)-\(safeVer)\(suffix).ipa")
            outputURL = output
            let iconFile: URL? = {
                switch options.icon {
                case .meowtok: return modDir.appendingPathComponent("icon.png")
                case .tiktok: return nil
                case .custom(let u): return u
                }
            }()
            Self.discardInBackground(work)
            BuildLog.add("patch start (\(mode))")
            patchWorkerActive = true
            defer { patchWorkerActive = false }
            let report = try await IPAPatcher.patch(
                tiktok: Self.tiktokURL, modDir: modDir, output: output, workDir: work,
                options: opts, iconFile: iconFile, credentials: creds, zipLevel: mode == .install ? 0 : 1,
                preSigned: mode == .jailbreak,
                displayVersion: release.displayVersion, updateName: release.updateName,
                betaTicket: betaTicket(for: release),
                onStage: { stage in
                    BuildLog.add("stage \(stage)")
                    Task { @MainActor [weak self] in
                        guard let self, myGen == self.runGen, case .patching = self.phase else { return }
                        withAnimation(.spring()) { self.phase = .patching(stage) }
                    }
                },
                onProgress: { fraction in
                    Task { @MainActor [weak self] in
                        guard let self, myGen == self.runGen else { return }
                        self.packProgress = fraction
                    }
                })
            creds?.wipe()
            Self.discardInBackground(work)
            if myGen == runGen {
                finishingWatch?.cancel()
                finishingSlow = false
                warnings = report.warnings
            }
            BuildLog.add("patch done (main) · \(BuildLog.footprint())")
            try Task.checkCancellation()

            // 3a. Export: hand the file to the share sheet (Files, AirDrop, SideStore, eSign…).
            if mode == .export {
                exportedForJailbreak = false
                // 1.2.1 log (owner, iOS 27): the IPA was ready 29 s in («export ready»), the screen stayed on «IPA упакован,
                // завершаю». The result is now shown without an animated transition.
                phase = .exported(output)
                BuildLog.add("export ready")
                BuildLog.stopMainThreadWatch()
                dropTikTokIfNotKept()
                Haptics.success()
                endBackgroundWork()
                return
            }

            // 3b. Jailbreak (1.0.17, owner's TrollStore log: the «без подписи» IPA went through TrollStore, which signed
            // each binary fine and then died in its bundle-wide `ldid -s` — «_assert(): target.sputn(data, writ) == writ»,
            // ldid could not write the re-signed 900 MB MusicallyCore — → 175). The jailbreak build is already signed
            // the way the owner's fakesign script does it (each binary on its own, its entitlements kept) and carries
            // Info.plist TSBundlePreSigned = true, so TrollStore installs it as it is and never runs that step.
            // Two ways from the result card: «Открыть в TrollStore» (the share sheet → TrollStore) or «Установить через
            // AppSync» (iOS's own installer; AppSync Unified lets the fake signature through).
            if mode == .jailbreak {
                jailbreakBuild = (output, release, report.inputVersion)
                exportedForJailbreak = true
                phase = .exported(output)
                BuildLog.add("jailbreak build ready")
                BuildLog.stopMainThreadWatch()
                dropTikTokIfNotKept()
                Haptics.success()
                endBackgroundWork()
                return
            }

            // 3c. Install: serve on 127.0.0.1 and hand the HTTPS manifest to iOS (certificate).
            try await installOverItms(output, release: release, version: report.inputVersion, bundleID: opts.bundleID)
        } catch is CancellationError {
            Self.discardInBackground(work)
            if let out = outputURL { try? fm.removeItem(at: out) }
            if myGen == runGen {
                BuildLog.stopMainThreadWatch()
                try? fm.removeItem(at: Self.tiktokDownloadURL)
                BuildLog.add("cancelled")
                phase = .idle
                endBackgroundWork()
            }
        } catch {
            Self.discardInBackground(work)
            if myGen == runGen {
                BuildLog.stopMainThreadWatch()
                BuildLog.add("failed: \(error.localizedDescription)")
                try? fm.removeItem(at: Self.tiktokDownloadURL)
                stopServer()
                fail(error.localizedDescription)
                endBackgroundWork()
            }
        }
    }

    /// Serve the built IPA on 127.0.0.1 and hand iOS the HTTPS manifest (itms-services).
    private func installOverItms(_ output: URL, release: GHRelease, version: String, bundleID: String? = nil) async throws {
        let effectiveBundleID = bundleID ?? options.bundleID
        let manifest = ReleaseSource.manifestURL(bundleID: effectiveBundleID,
                                                 title: options.displayName.isEmpty ? "MeowTok" : options.displayName,
                                                 version: version)
        withAnimation(.spring()) { phase = .preparingInstall }
        BuildLog.add("checking install manifest")
        try await checkManifest(manifest, expectedBundleID: effectiveBundleID)
        try startServer(serving: output, release: release, bundleID: effectiveBundleID)
        phase = .waitingForInstaller
        let link = "itms-services://?action=download-manifest&url="
            + (manifest.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
        BuildLog.add("install: opening itms-services")
        guard let url = URL(string: link), await UIApplication.shared.open(url) else {
            BuildLog.add("install: iOS refused the itms-services link")
            throw PatchError.failed(T("iOS не открыл ссылку установки (itms-services)."))
        }
    }

    /// «Установить через AppSync» on the jailbreak result card.
    func installJailbreakViaAppSync() {
        guard !phase.isBusy, !patchWorkerActive,
              let b = jailbreakBuild, FileManager.default.fileExists(atPath: b.url.path) else { return }
        BuildLog.add("install (jailbreak, AppSync): \(b.url.lastPathComponent)")
        Haptics.tap()
        runGen &+= 1
        let myGen = runGen
        beginBackgroundWork()
        UIApplication.shared.isIdleTimerDisabled = true
        job = Task { [weak self] in
            guard let self else { return }
            do {
                try await self.installOverItms(b.url, release: b.release, version: b.version)
            } catch is CancellationError {
                if myGen == self.runGen {
                    self.stopServer()
                    self.phase = .idle
                    self.endBackgroundWork()
                }
            } catch {
                if myGen == self.runGen {
                    self.stopServer()
                    self.fail(error.localizedDescription)
                    self.endBackgroundWork()
                }
            }
        }
    }

    private func prepareMod(_ release: GHRelease, _ asset: GHAsset) async throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: Self.modsDir, withIntermediateDirectories: true)
        let safeTag = Self.safePathToken(release.tagName, fallback: "mod-\(release.id)")
        let zip = try Self.safeChildURL(in: Self.modsDir, name: "\(safeTag).zip")
        let dir = try Self.safeChildURL(in: Self.modsDir, name: safeTag, isDirectory: true)
        let expected = release.expectedSHA256(of: asset)
        var ok = false
        if let expected, fm.fileExists(atPath: zip.path) {
            phase = .verifying
            ok = (try? await Self.hash(zip)) == expected
        }
        if !ok {
            phase = .downloadingMod(received: 0, total: asset.size)
            // Beta packages are behind the token, like the beta feed itself.
            var headers: [String: String] = [:]
            if BetaAccess.isBetaURL(asset.browserDownloadUrl), let t = BetaAccess.credential {
                headers = try await BetaAccess.signedHeaders(t, method: "GET", url: asset.browserDownloadUrl)
            }
            _ = try await Downloader().download(asset.browserDownloadUrl, to: zip, headers: headers,
                                                maxBytes: 256 * 1024 * 1024) { got, total in
                Task { @MainActor [weak self] in
                    guard let self, case .downloadingMod = self.phase else { return }
                    self.phase = .downloadingMod(received: got, total: total > 0 ? total : asset.size)
                }
            }
            try Task.checkCancellation()
            if let expected {
                phase = .verifying
                let actual = try await Self.hash(zip)
                if actual != expected {
                    try? fm.removeItem(at: zip)
                    throw DownloadError.checksum(expected: expected, actual: actual)
                }
            } else {
                BuildLog.add("warn: release asset \(asset.name) has no SHA-256 digest in feed")
            }
            try? fm.removeItem(at: dir)
        }
        if !fm.fileExists(atPath: dir.appendingPathComponent("mod.json").path) {
            try await Task.detached(priority: .userInitiated) { try IPAPatcher.unzip(zip, to: dir) }.value
        }
        return dir
    }

    /// Make sure the server's manifest is reachable and matches this build (bundle id, our port), so a
    /// server problem is reported here and not as a silent no-op install prompt.
    private func checkManifest(_ url: URL, expectedBundleID: String) async throws {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.httpMethod = "GET"
        guard let (data, resp) = try? await SafeHTTP.data(for: req, maxBytes: 64 * 1024, allowHTTPSRedirects: true),
              (resp as? HTTPURLResponse)?.statusCode == 200 else {
            throw PatchError.failed(T("Сервер установки %@ не ответил. Проверь интернет и нажми «Повторить».", ReleaseSource.slug))
        }
        let expectedURL = "http://127.0.0.1:\(LocalServer.port)\(LocalServer.ipaPath)"
        guard let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let items = plist["items"] as? [[String: Any]],
              let first = items.first,
              let assets = first["assets"] as? [[String: Any]],
              let pkg = assets.first(where: { ($0["kind"] as? String) == "software-package" }),
              (pkg["url"] as? String) == expectedURL,
              let meta = first["metadata"] as? [String: Any],
              (meta["bundle-identifier"] as? String) == expectedBundleID else {
            throw PatchError.failed(T("Сервер вернул manifest не для %@ — обнови server/releases-worker.", expectedBundleID))
        }
    }

    private func startServer(serving file: URL, release: GHRelease, bundleID: String? = nil) throws {
        serverIdleStop?.cancel()
        interruptedGrace?.cancel()
        let teamID = identity?.provision.teamID ?? ""
        let effectiveBundleID = bundleID ?? options.bundleID
        try server.start(serving: file) { [weak self] event in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch event {
                case .requested:
                    BuildLog.add("install: iOS asked for the IPA")
                    self.interruptedGrace?.cancel()
                    withAnimation(.spring()) { self.phase = .transferring(sent: 0, total: 0) }
                case .progress(let sent, let total):
                    self.interruptedGrace?.cancel()
                    // 1.3.3: every quarter of the file goes to the log (where an install stops is the first question).
                    if total > 0 {
                        let q = Int(sent * 4 / total)
                        if q > self.loggedQuarter { self.loggedQuarter = q; BuildLog.add("install: sent \(q * 25)% (\(sent)/\(total))") }
                    }
                    self.phase = .transferring(sent: sent, total: total)
                case .finished:
                    BuildLog.add("install: IPA handed to iOS, installd takes it from here")
                    BuildLog.stopMainThreadWatch()
                    UIApplication.shared.isIdleTimerDisabled = false
                    self.interruptedGrace?.cancel()
                    withAnimation(.spring()) { self.phase = .installing }
                    self.dropTikTokIfNotKept()
                    Haptics.success()
                    self.record(InstallRecord(tag: release.tagName, teamID: teamID, bundleID: effectiveBundleID, date: Date(),
                                              build: release.modBuild))
                    self.scheduleServerStop(after: 90)
                case .interrupted(let sent, let total, let why):
                    BuildLog.add("install: iOS dropped the download at \(sent)/\(total): \(why)")
                    self.installerHungUp(sent: sent, total: total, why: why, bundleID: effectiveBundleID)
                case .failed(let why):
                    BuildLog.add("install: server failed: \(why)")
                    self.fail(why)
                    self.stopServer()
                }
            }
        }
        loggedQuarter = 0
        BuildLog.add("install: serving \(file.lastPathComponent) on 127.0.0.1, waiting for iOS")
        // If iOS never asks for the file (user tapped "Cancel" on the prompt), stop serving eventually.
        scheduleServerStop(after: 600)
    }

    /// installd closed the connection mid-file (Broken pipe / reset). It may come back with a new request,
    /// so wait a little; if it doesn't, the usual cause is an installed app with the same bundle ID signed
    /// by someone else (another mod, the App Store TikTok): iOS checks the signature while streaming
    /// and drops the download. Nothing on iOS lets an app see what is installed, so this is explained, not detected.
    private func installerHungUp(sent: Int64, total: Int64, why: String, bundleID: String) {
        interruptedGrace?.cancel()
        interruptedGrace = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self else { return }
                if case .transferring = self.phase {} else if self.phase != .waitingForInstaller { return }
                self.stopServer()
                self.fail(T("iOS прервал загрузку на %@ из %@. Чаще всего так бывает, когда на iPhone уже стоит TikTok или другой мод с тем же bundle ID (%@), подписанный другим сертификатом: iOS не ставит приложение поверх чужой подписи.\n\nЧто сделать: удали установленный TikTok или мод (его данные пропадут) и нажми «Повторить». Или поменяй Bundle ID в параметрах — тогда MeowTok встанет рядом, но вход в аккаунт не сохранится.",
                              Format.bytes(sent), Format.bytes(total), bundleID)
                          + "\n\n" + T("Техническая причина: %@", why))
                self.endBackgroundWork()
            }
        }
    }

    private var loggedQuarter = 0

    private func scheduleServerStop(after seconds: UInt64) {
        serverIdleStop?.cancel()
        serverIdleStop = Task { [weak self] in
            try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self else { return }
                self.stopServer()
                if self.phase == .waitingForInstaller {
                    BuildLog.add("install: iOS never asked for the IPA, server stopped")
                    self.phase = .idle
                } else if case .transferring = self.phase {
                    BuildLog.add("install: transfer idle timeout, server stopped")
                    self.phase = .idle
                }
                self.endBackgroundWork()
            }
        }
    }

    private func stopServer() {
        serverIdleStop?.cancel()
        server.stop()
        BuildLog.stopMainThreadWatch()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func record(_ r: InstallRecord) {
        lastInstall = r
        if let d = try? JSONEncoder().encode(r) { UserDefaults.standard.set(d, forKey: "lastInstall") }
    }

    private func fail(_ message: String) {
        finishingWatch?.cancel()
        finishingSlow = false
        withAnimation(.spring()) { phase = .failed(message) }
        Haptics.error()
    }

    private func beginBackgroundWork() {
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "meowtok-build") { [weak self] in
            Task { @MainActor in self?.endBackgroundWork() }
        }
    }

    private func endBackgroundWork() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    private static func hash(_ url: URL) async throws -> String {
        try await Task.detached(priority: .userInitiated) { try FileChecks.sha256(of: url) }.value
    }
}
