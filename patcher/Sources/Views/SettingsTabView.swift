// MeowPatcher — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
import SwiftUI
import UniformTypeIdentifiers

struct SettingsTabView: View {
    @ObservedObject private var l10n = MeowL10n.shared
    @ObservedObject private var theme = MeowThemeStore.shared
    @ObservedObject private var certs = MeowCertVault.shared
    @ObservedObject private var engine = MeowPatcherEngine.shared

    @State private var showP12Picker = false
    @State private var showProvPicker = false
    @State private var pendingP12URL: URL?
    @State private var p12Password: String = ""
    @State private var showPasswordSheet = false
    @State private var cacheCleared = false

    var body: some View {
        NavigationView {
            ZStack {
                MeowAmbientBackground()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        certCard
                        appearanceCard
                        toolsCard
                        logCard
                        aboutCard
                    }
                    .padding(16)
                }
            }
            .navigationTitle(L("Настройки"))
            .sheet(isPresented: $showP12Picker) {
                MeowDocumentPicker(types: [.pkcs12, .item]) { url in
                    pendingP12URL = url
                    p12Password = ""
                    showPasswordSheet = true
                }
            }
            .sheet(isPresented: $showProvPicker) {
                MeowDocumentPicker(types: [.item]) { url in
                    _ = certs.importProvision(from: url)
                }
            }
            .sheet(isPresented: $showPasswordSheet) {
                NavigationView {
                    ZStack {
                        MeowAmbientBackground()
                        VStack(spacing: 16) {
                            SecureField(L("Пароль от .p12"), text: $p12Password)
                                .textFieldStyle(.roundedBorder)
                            if let err = certs.lastError {
                                Text(err)
                                    .font(.system(size: 13))
                                    .foregroundColor(MeowPalette.danger)
                            }
                            Button(L("Сохранить")) {
                                if let u = pendingP12URL, certs.importP12(from: u, password: p12Password) {
                                    showPasswordSheet = false
                                }
                            }
                            .buttonStyle(MeowPrimaryButtonStyle())
                            Spacer()
                        }
                        .padding(20)
                    }
                    .navigationTitle(L("Пароль от .p12"))
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(L("Отмена")) { showPasswordSheet = false }
                        }
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private var certCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(L("Подпись сертификатом"), systemImage: "checkmark.shield.fill")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(MeowPalette.textPrimary)
                Spacer()
                MeowPillBadge(
                    text: certs.isReadyForSigning ? "OK" : "Ad-Hoc",
                    color: certs.isReadyForSigning ? MeowPalette.success : MeowPalette.accent
                )
            }

            if let cn = certs.certCommonName {
                VStack(alignment: .leading, spacing: 4) {
                    Text(cn)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(MeowPalette.success)
                    if let exp = certs.certExpiry {
                        Text(exp)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(MeowPalette.textSecondary)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MeowPalette.surfaceSoft))
            } else {
                Text(L("Подходит для SideStore, AltStore, TrollStore, ESign"))
                    .font(.system(size: 13))
                    .foregroundColor(MeowPalette.textSecondary)
            }

            Text(certs.hasProvision ? "✓ \(L("Профиль загружен"))" : L("Профиль не выбран"))
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(certs.hasProvision ? MeowPalette.success : MeowPalette.textSecondary)

            HStack(spacing: 10) {
                Button(L("Импорт .p12")) { showP12Picker = true }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(MeowPalette.accent)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(MeowPalette.accent.opacity(0.15)))

                Button(L("Импорт .mobileprovision")) { showProvPicker = true }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(MeowPalette.accent)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(MeowPalette.accent.opacity(0.15)))
            }

            if certs.certCommonName != nil || certs.hasProvision {
                Button(L("Удалить сертификат")) { certs.clearAll() }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(MeowPalette.danger)
            }
        }
        .meowCard()
    }

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(L("Акцентный цвет"), systemImage: "paintpalette.fill")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(MeowPalette.textPrimary)
                Spacer()
                HStack(spacing: 10) {
                    ForEach(MeowAccentPreset.allCases) { p in
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { theme.preset = p }
                        } label: {
                            Circle()
                                .fill(LinearGradient(colors: [p.primary, p.secondary], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 26, height: 26)
                                .overlay(
                                    Circle().stroke(Color.white, lineWidth: theme.preset == p ? 2.5 : 0)
                                )
                        }
                    }
                }
            }

            Divider().background(MeowPalette.hairline)

            HStack {
                Label(L("Язык интерфейса"), systemImage: "globe")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(MeowPalette.textPrimary)
                Spacer()
                Picker("", selection: $l10n.lang) {
                    ForEach(MeowL10n.Lang.allCases) { lang in
                        Text(lang.title).tag(lang)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 165)
            }
        }
        .meowCard()
    }

    private var toolsCard: some View {
        Button {
            MeowReleaseService.shared.clearCache()
            cacheCleared = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "trash.circle.fill")
                    .font(.system(size: 20))
                    .foregroundColor(MeowPalette.warning)
                Text(cacheCleared ? L("Кэш очищен") : L("Очистить кэш загрузок"))
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundColor(MeowPalette.textPrimary)
                Spacer()
            }
        }
        .buttonStyle(.plain)
        .meowCard(padding: 15, radius: 20)
    }

    private var logCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L("Журнал сборки"), systemImage: "terminal.fill")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(MeowPalette.textPrimary)
            if engine.logLines.isEmpty {
                Text(L("Готов к сборке"))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(MeowPalette.textSecondary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(engine.logLines.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(MeowPalette.textSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .frame(maxHeight: 150)
            }
        }
        .meowCard()
    }

    private var aboutCard: some View {
        HStack(spacing: 14) {
            MeowAppArtwork(size: 52, cornerRadius: 14)
            VStack(alignment: .leading, spacing: 4) {
                Text("MeowPatcher 2.0.2")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(MeowPalette.textPrimary)
                Text(L("Автор: @m3owmeres · Оригинальный патчер MeowTok"))
                    .font(.system(size: 12.5))
                    .foregroundColor(MeowPalette.textSecondary)
                if let gh = URL(string: "https://github.com/MrNoCat/MeowTok") {
                    Link(L("Открыть GitHub"), destination: gh)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(MeowPalette.accent)
                }
            }
            Spacer()
        }
        .meowCard()
    }
}
