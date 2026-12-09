// MeowPatcher — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
import SwiftUI

@main
struct MeowPatcherApp: App {
    @ObservedObject private var l10n = MeowL10n.shared
    @ObservedObject private var theme = MeowThemeStore.shared
    @State private var selectedTab = 0

    var body: some Scene {
        WindowGroup {
            TabView(selection: $selectedTab) {
                PatcherHomeView()
                    .tabItem {
                        Label(L("Патчер"), systemImage: "wand.and.stars")
                    }
                    .tag(0)

                LibraryView()
                    .tabItem {
                        Label(L("Готовые IPA"), systemImage: "shippingbox.fill")
                    }
                    .tag(1)

                SettingsTabView()
                    .tabItem {
                        Label(L("Настройки"), systemImage: "gearshape.fill")
                    }
                    .tag(2)
            }
            .accentColor(MeowPalette.accent)
            .preferredColorScheme(.dark)
            .onOpenURL { url in
                handleIncomingURL(url)
            }
        }
    }

    private func handleIncomingURL(_ url: URL) {
        let ext = url.pathExtension.lowercased()
        if ext == "ipa" {
            MeowPatcherEngine.shared.importSourceIPA(from: url)
            selectedTab = 0
        } else if ext == "zip" {
            MeowPatcherEngine.shared.importLocalModZip(from: url)
            selectedTab = 0
        } else if ext == "mobileprovision" {
            _ = MeowCertVault.shared.importProvision(from: url)
            selectedTab = 2
        }
    }
}
