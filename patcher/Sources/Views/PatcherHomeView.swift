// MeowPatcher — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
import SwiftUI
import UniformTypeIdentifiers

struct PatcherHomeView: View {
    @ObservedObject private var l10n = MeowL10n.shared
    @ObservedObject private var releases = MeowReleaseService.shared
    @ObservedObject private var engine = MeowPatcherEngine.shared
    @ObservedObject private var certs = MeowCertVault.shared

    @State private var showIPAPicker = false
    @State private var showModZipPicker = false
    @State private var showIconPicker = false
    @State private var shareURL: URL?

    var body: some View {
        NavigationView {
            ZStack {
                MeowPalette.bgGradient.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        headerBanner
                        releaseCard
                        sourceIPACard
                        optionsCard
                        buildActionSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                }
            }
            .navigationBarHidden(true)
            .sheet(isPresented: $showIPAPicker) {
                MeowDocumentPicker(types: [.item]) { url in
                    engine.importSourceIPA(from: url)
                }
            }
            .sheet(isPresented: $showModZipPicker) {
                MeowDocumentPicker(types: [.zip, .item]) { url in
                    engine.importLocalModZip(from: url)
                }
            }
            .sheet(isPresented: $showIconPicker) {
                MeowPhotoPicker { img in
                    engine.customIconImage = img
                }
            }
            .sheet(item: Binding(
                get: { shareURL.map { ShareBox(url: $0) } },
                set: { shareURL = $0?.url }
            )) { box in
                MeowShareSheet(items: [box.url])
            }
            .task {
                if releases.releases.isEmpty {
                    await releases.fetchReleases()
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private struct ShareBox: Identifiable {
        let id = UUID()
        let url: URL
    }

    private var headerBanner: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(MeowPalette.accentGradient)
                    .frame(width: 52, height: 52)
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(Color(red: 0.04, green: 0.06, blue: 0.10))
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("MeowPatcher 2.0")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundColor(MeowPalette.textPrimary)
                Text(certs.isReadyForSigning
                     ? "\(L("Активный сертификат")): \(certs.certCommonName ?? "")"
                     : L("Без сертификата (Ad-Hoc)"))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(certs.isReadyForSigning ? MeowPalette.success : MeowPalette.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(.vertical, 4)
    }

    private var releaseCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(L("Последний релиз MeowTok"), systemImage: "sparkles")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(MeowPalette.textPrimary)
                Spacer()
                Button {
                    Task { await releases.fetchReleases() }
                } label: {
                    if releases.isLoading {
                        ProgressView().tint(MeowPalette.accent)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(MeowPalette.accent)
                    }
                }
            }

            if let local = engine.localModZipURL {
                HStack {
                    Image(systemName: "doc.zipper")
                        .foregroundColor(MeowPalette.warning)
                    Text(local.lastPathComponent)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(MeowPalette.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    Button(L("Сбросить")) {
                        engine.localModZipURL = nil
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(MeowPalette.danger)
                }
            } else if let rel = releases.selectedRelease {
                HStack {
                    Menu {
                        ForEach(releases.releases) { r in
                            Button {
                                releases.selectedRelease = r
                            } label: {
                                Text("\(r.tag) \(r.id == rel.id ? "✓" : "")")
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(rel.tag)
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .foregroundColor(MeowPalette.accent)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(MeowPalette.accent)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(MeowPalette.accent.opacity(0.14)))
                    }

                    Spacer()

                    if releases.cachedModURL(for: rel) != nil {
                        Label(L("Скачан"), systemImage: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(MeowPalette.success)
                    } else if releases.isDownloading {
                        ProgressView(value: releases.downloadProgress)
                            .frame(width: 80)
                            .tint(MeowPalette.accent)
                    } else {
                        Text(ByteCountFormatter.string(fromByteCount: rel.modZipSize, countStyle: .file))
                            .font(.system(size: 13))
                            .foregroundColor(MeowPalette.textSecondary)
                    }
                }
            } else if let err = releases.errorMessage {
                Text(err)
                    .font(.system(size: 13))
                    .foregroundColor(MeowPalette.danger)
            } else {
                Text(L("Проверка релизов…"))
                    .font(.system(size: 13))
                    .foregroundColor(MeowPalette.textSecondary)
            }

            Button {
                showModZipPicker = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "folder.badge.plus")
                    Text(L("Использовать локальный .zip"))
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(MeowPalette.textSecondary)
            }
        }
        .meowCard()
    }

    private var sourceIPACard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L("Исходный TikTok IPA"), systemImage: "app.badge.fill")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(MeowPalette.textPrimary)
                Spacer()
                Button(engine.sourceIPAURL == nil ? L("Выбрать TikTok .ipa") : L("Заменить")) {
                    showIPAPicker = true
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(MeowPalette.accent)
            }

            if let name = engine.sourceIPAName {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundColor(MeowPalette.success)
                    Text(name)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(MeowPalette.textPrimary)
                        .lineLimit(1)
                }
            } else {
                Text(L("Нужен расшифрованный TikTok 48.0.0 .ipa"))
                    .font(.system(size: 13))
                    .foregroundColor(MeowPalette.textSecondary)
            }
        }
        .meowCard()
    }

    private var optionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(L("Параметры сборки"), systemImage: "slider.horizontal.3")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(MeowPalette.textPrimary)

            VStack(spacing: 10) {
                HStack {
                    Text(L("Название приложения"))
                        .font(.system(size: 14))
                        .foregroundColor(MeowPalette.textSecondary)
                    Spacer()
                    TextField(L("Оставить TikTok"), text: $engine.customDisplayName)
                        .multilineTextAlignment(.trailing)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(MeowPalette.textPrimary)
                        .frame(maxWidth: 165)
                }

                Divider().background(MeowPalette.border)

                HStack {
                    Text(L("Bundle ID"))
                        .font(.system(size: 14))
                        .foregroundColor(MeowPalette.textSecondary)
                    Spacer()
                    TextField(L("Оставить стандартный"), text: $engine.customBundleID)
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(MeowPalette.textPrimary)
                        .frame(maxWidth: 180)
                }

                Divider().background(MeowPalette.border)

                Toggle(L("Удалить расширения (PlugIns)"), isOn: $engine.removeExtensions)
                    .font(.system(size: 14))
                    .foregroundColor(MeowPalette.textPrimary)
                    .tint(MeowPalette.accent)

                Toggle(L("Доступ к файлам (Files)"), isOn: $engine.enableFileSharing)
                    .font(.system(size: 14))
                    .foregroundColor(MeowPalette.textPrimary)
                    .tint(MeowPalette.accent)

                Toggle(L("Режим TrollStore (PreSigned)"), isOn: $engine.trollStorePreSigned)
                    .font(.system(size: 14))
                    .foregroundColor(MeowPalette.textPrimary)
                    .tint(MeowPalette.accent)

                Toggle(L("Быстро (без сжатия)"), isOn: $engine.fastZip)
                    .font(.system(size: 14))
                    .foregroundColor(MeowPalette.textPrimary)
                    .tint(MeowPalette.accent)

                Divider().background(MeowPalette.border)

                HStack {
                    Text(L("Своя иконка приложения"))
                        .font(.system(size: 14))
                        .foregroundColor(MeowPalette.textPrimary)
                    Spacer()
                    if let icon = engine.customIconImage {
                        Image(uiImage: icon)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 28, height: 28)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        Button(L("Сбросить")) {
                            engine.customIconImage = nil
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(MeowPalette.danger)
                    } else {
                        Button(L("Выбрать из фото")) {
                            showIconPicker = true
                        }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(MeowPalette.accent)
                    }
                }
            }
        }
        .meowCard()
    }

    private var buildActionSection: some View {
        VStack(spacing: 12) {
            if engine.isBuilding {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(engine.stageLabel)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(MeowPalette.textPrimary)
                        Spacer()
                        Text("\(Int(engine.progress * 100))%")
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                            .foregroundColor(MeowPalette.accent)
                    }
                    ProgressView(value: engine.progress)
                        .tint(MeowPalette.accent)
                }
                .meowCard()
            }

            if let err = engine.lastError {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(MeowPalette.danger)
                    Text(err)
                        .font(.system(size: 13))
                        .foregroundColor(MeowPalette.textPrimary)
                    Spacer()
                }
                .meowCard()
            }

            if let built = engine.lastBuiltIPA {
                VStack(spacing: 10) {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(MeowPalette.success)
                        Text(L("Готово! IPA сохранён"))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(MeowPalette.textPrimary)
                        Spacer()
                    }
                    Button {
                        shareURL = built
                    } label: {
                        Label(L("Поделиться / Установить"), systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(MeowPrimaryButtonStyle())
                }
                .meowCard()
            }

            let canBuild = !engine.isBuilding && engine.sourceIPAURL != nil && (engine.localModZipURL != nil || releases.selectedRelease != nil)
            Button {
                Task { await engine.buildIPA() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: engine.isBuilding ? "gearshape.2.fill" : "hammer.fill")
                    Text(engine.isBuilding ? L("Сборка выполняется…") : L("Собрать MeowTok.ipa"))
                }
            }
            .buttonStyle(MeowPrimaryButtonStyle(disabled: !canBuild))
            .disabled(!canBuild)
        }
    }
}
