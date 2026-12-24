// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import BackgroundTasks
import Foundation
import UserNotifications

/// "Вышла MeowTok X — обнови": a BGAppRefreshTask re-reads the feed while the app is closed and posts a local
/// notification once per new release. iOS decides when (and whether) refresh runs — usually a few times a day,
/// never if Background App Refresh is off for the app.
enum UpdateNotifier {
    static let defaultTaskID = "com.m3owmeres.meowpatcher.refresh"
    private static let seenKey = "update.seenTag"
    private static let seenPatcherKey = "update.seenPatcher"
    private static var didRegister = false

    /// Reads the actual permitted background refresh identifier from Info.plist.
    /// Sideloaders (AltStore, SideStore, Sideloadly, eSign, Feather, etc.) often rewrite CFBundleIdentifier
    /// or strip UIBackgroundModes / BGTaskSchedulerPermittedIdentifiers — registering an unlisted ID throws
    /// an uncaught NSInternalInconsistencyException and crashes on launch.
    private static var permittedTaskID: String? {
        let modes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String] ?? []
        guard modes.contains("fetch") else { return nil }
        let ids = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String] ?? []
        if ids.contains(defaultTaskID) { return defaultTaskID }
        return ids.first { !$0.isEmpty }
    }

    /// Must run before the app finishes launching (PatcherApp.init).
    static func register() {
        guard !didRegister, let id = permittedTaskID else { return }
        var registered = false
        if let err = ct_try_objc({
            registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: nil) { task in
                guard let task = task as? BGAppRefreshTask else { return task.setTaskCompleted(success: false) }
                schedule()
                let work = Task {
                    let ok = await backgroundCheck()
                    task.setTaskCompleted(success: ok)
                }
                task.expirationHandler = { work.cancel() }
            }
        }) {
            BuildLog.add("BGTaskScheduler register skipped: \(err)")
        } else {
            didRegister = registered
        }
    }

    static func schedule() {
        guard didRegister, let id = permittedTaskID else { return }
        _ = ct_try_objc {
            let req = BGAppRefreshTaskRequest(identifier: id)
            req.earliestBeginDate = Date(timeIntervalSinceNow: 3 * 3600)
            try? BGTaskScheduler.shared.submit(req)
        }
    }

    private static func safeNotificationCenter() -> UNUserNotificationCenter? {
        var center: UNUserNotificationCenter?
        if let err = ct_try_objc({ center = UNUserNotificationCenter.current() }) {
            BuildLog.add("UNUserNotificationCenter unavailable: \(err)")
            return nil
        }
        return center
    }

    static func requestPermission() async {
        guard let center = safeNotificationCenter() else { return }
        guard await center.notificationSettings().authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    /// The app is open and shows the feed: whatever is newest now counts as seen, so no notification repeats it.
    static func markSeen(_ releases: [GHRelease]) {
        if let tag = releases.first?.tagName { UserDefaults.standard.set(tag, forKey: seenKey) }
        if let p = newestPatcher(releases) { UserDefaults.standard.set(p, forKey: seenPatcherKey) }
    }

    private static func newestPatcher(_ releases: [GHRelease]) -> String? {
        releases.first?.patcherVersion
    }

    private static func tagVersion(_ tag: String) -> String { tag.hasPrefix("v") ? String(tag.dropFirst()) : tag }

    /// 1.3.0: «Уведомлять о новых версиях» in Settings (on by default).
    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "notify.updates") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "notify.updates") }
    }

    static func backgroundCheck() async -> Bool {
        guard enabled else { return true }
        guard let releases = try? await ReleaseFeed.fetch(), let latest = releases.first else { return false }
        guard !Task.isCancelled else { return false }
        let d = UserDefaults.standard
        let installRec = d.data(forKey: "lastInstall")
            .flatMap { try? JSONDecoder().decode(InstallRecord.self, from: $0) }
        let installed = installRec?.tag
        let seen = d.string(forKey: seenKey)
        // Baseline = the newer of "installed" and "already told / seen in the app".
        let baseline = [installed, seen].compactMap { $0 }
            .max { VersionOrder.isNewer(tagVersion($1), than: tagVersion($0)) }

        var hasNewerMod = false
        if latest.tagName != seen, let baseline, latest.tagName != baseline {
            if let newBuild = latest.modBuild, let haveBuild = installRec?.build, baseline == installed {
                hasNewerMod = newBuild > haveBuild
            } else {
                hasNewerMod = VersionOrder.isNewer(latest.version, than: tagVersion(baseline))
            }
        }
        if hasNewerMod {
            await post(id: "mod-\(latest.tagName)", title: T("Вышла %@", latest.title),
                       body: T("Обнови — открой MeowPatcher и нажми «Обновить»."))
        }
        guard !Task.isCancelled else { return false }
        // First run with nothing to compare against: remember silently instead of notifying about an old build.
        d.set(latest.tagName, forKey: seenKey)

        let mine = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        if let p = newestPatcher(releases), VersionOrder.isNewer(p, than: mine),
           p != d.string(forKey: seenPatcherKey) {
            await post(id: "patcher-\(p)", title: T("Вышел MeowPatcher %@", p),
                       body: T("Скачай новый IPA патчера и переподпиши."))
            d.set(p, forKey: seenPatcherKey)
        }
        return true
    }

    private static func post(id: String, title: String, body: String) async {
        guard let center = safeNotificationCenter() else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }
}
