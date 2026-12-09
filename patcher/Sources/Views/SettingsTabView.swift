// MeowPatcher — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
import SwiftUI
import UniformTypeIdentifiers

struct SettingsTabView: View {
    @ObservedObject private var l10n = MeowL10n.shared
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
                MeowPalette.bgGradient.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 16) {
                        certCard
                        languageCard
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
                        MeowPalette.bgGradient.ignoresSafeArea()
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
            Label(L("Подпись сертификатом"), systemImage: "checkmark.shield.fill")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(MeowPalette.textPrimary)

            if let cn = certs.certCommonName {
                VStack(alignment: .leading, spacing: 4) {
                    Text(cn)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(MeowPalette.success)
                    if let exp = certs.certExpiry {
                        Text(exp)
                            .font(.system(size: 12))
                            .foregroundColor(MeowPalette.textSecondary)
                    }
                }
            } else {
                Text(L("Подходит для SideStore, AltStore, TrollStore, ESign"))
                    .font(.system(size: 13))
                    .foregroundColor(MeowPalette.textSecondary)
            }

            Text(certs.hasProvision ? "✓ \(L("Профиль загружен"))" : L("Профиль не выбран"))
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(certs.hasProvision ? MeowPalette.success : MeowPalette.textSecondary)

            HStack(spacing: 10) {
                Button(L("Импорт .p12")) { showP12Picker = true }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(MeowPalette.accent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(MeowPalette.accent.opacity(0.14)))

                Button(L("Импорт .mobileprovision")) { showProvPicker = true }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(MeowPalette.accent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(MeowPalette.accent.opacity(0.14)))
            }

            if certs.certCommonName != nil || certs.hasProvision {
                Button(L("Удалить сертификат")) { certs.clearAll() }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(MeowPalette.danger)
            }
        }
        .meowCard()
    }

    private var languageCard: some View {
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
            .frame(width: 170)
        }
        .meowCard()
    }

    private var toolsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                MeowReleaseService.shared.clearCache()
                cacheCleared = true
            } label: {
                HStack {
                    Image(systemName: "trash.circle")
                        .foregroundColor(MeowPalette.warning)
                    Text(cacheCleared ? L("Кэш очищен") : L("Очистить кэш загрузок"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(MeowPalette.textPrimary)
                    Spacer()
                }
            }
        }
        .meowCard()
    }

    private var logCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(L("Журнал сборки"), systemImage: "terminal.fill")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(MeowPalette.textPrimary)
            if engine.logLines.isEmpty {
                Text(L("Готов к сборке"))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(MeowPalette.textSecondary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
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
        VStack(alignment: .leading, spacing: 8) {
            Label(L("О приложении"), systemImage: "info.circle.fill")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(MeowPalette.textPrimary)
            Text("MeowPatcher 2.0.0")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(MeowPalette.accent)
            Text(L("Автор: @m3owmeres · Оригинальный патчер MeowTok"))
                .font(.system(size: 13))
                .foregroundColor(MeowPalette.textSecondary)
            if let gh = URL(string: "https://github.com/MrNoCat/MeowTok") {
                Link(L("Открыть GitHub"), destination: gh)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(MeowPalette.accent)
            }
        }
        .meowCard()
    }
}
