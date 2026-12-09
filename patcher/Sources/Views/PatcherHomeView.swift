// MeowPatcher — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
import SwiftUI
import UniformTypeIdentifiers

struct PatcherHomeView: View {
    @ObservedObject private var l10n = MeowL10n.shared
    @ObservedObject private var theme = MeowThemeStore.shared
    @ObservedObject private var releases = MeowReleaseService.shared
    @ObservedObject private var engine = MeowPatcherEngine.shared
    @ObservedObject private var certs = MeowCertVault.shared

    @State private var showIPAPicker = false
    @State private var showModZipPicker = false
    @State private var showIconPicker = false
    @State private var showOptions = false
    @State private var showNotes = false
    @State private var shareURL: URL?

    var body: some View {
        NavigationView {
            ZStack {
                MeowAmbientBackground()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        topStatusBar
                        productHeroCard
                        sourceIPACard
                        collapsibleOptionsCard
                        progressAndActionSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 34)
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

    private var topStatusBar: some View {
        HStack {
            Text("MeowPatcher")
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundColor(MeowPalette.textPrimary)
            Spacer()
            MeowPillBadge(
                text: certs.isReadyForSigning ? L("Подпись сертификатом") : "Ad-Hoc",
                color: certs.isReadyForSigning ? MeowPalette.success : MeowPalette.accent,
                icon: certs.isReadyForSigning ? "checkmark.shield.fill" : "sparkles"
            )
        }
        .padding(.horizontal, 2)
    }

    // Store-style MeowTok Hero Card
    private var productHeroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                MeowAppArtwork(size: 68, cornerRadius: 18)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text("MeowTok")
                            .font(.system(size: 21, weight: .bold, design: .rounded))
                            .foregroundColor(MeowPalette.textPrimary)
                        MeowPillBadge(text: "TikTok \(releases.activeTikTokVersion)", color: MeowPalette.accent)
                    }
                    Text(L("Кастомизация, бейджи, без рекламы и водяных знаков"))
                        .font(.system(size: 13))
                        .foregroundColor(MeowPalette.textSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }

            Divider().background(MeowPalette.hairline)

            HStack(spacing: 10) {
                if let local = engine.localModZipURL {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.zipper")
                            .foregroundColor(MeowPalette.warning)
                        Text(local.lastPathComponent)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(MeowPalette.textPrimary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button(L("Сбросить")) {
                        engine.localModZipURL = nil
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(MeowPalette.danger)
                } else if let rel = releases.selectedRelease {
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
                            Text(L("Версия мода"))
                                .font(.system(size: 13))
                                .foregroundColor(MeowPalette.textSecondary)
                            Text(rel.tag)
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundColor(MeowPalette.accent)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(MeowPalette.accent)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(MeowPalette.surfaceSoft))
                    }

                    Spacer()

                    if releases.cachedModURL(for: rel) != nil {
                        MeowPillBadge(text: L("Скачан"), color: MeowPalette.success, icon: "checkmark.circle.fill")
                    } else if releases.isDownloading {
                        ProgressView(value: releases.downloadProgress)
                            .frame(width: 72)
                            .tint(MeowPalette.accent)
                    } else {
                        Text(ByteCountFormatter.string(fromByteCount: rel.modZipSize, countStyle: .file))
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundColor(MeowPalette.textSecondary)
                    }

                    Button {
                        Task { await releases.fetchReleases() }
                    } label: {
                        if releases.isLoading {
                            ProgressView().tint(MeowPalette.accent)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(MeowPalette.accent)
                                .padding(7)
                                .background(Circle().fill(MeowPalette.accent.opacity(0.14)))
                        }
                    }
                } else if let err = releases.errorMessage {
                    Text(err)
                        .font(.system(size: 13))
                        .foregroundColor(MeowPalette.danger)
                    Spacer()
                    Button(L("Обновить")) { Task { await releases.fetchReleases() } }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(MeowPalette.accent)
                } else {
                    ProgressView().tint(MeowPalette.accent)
                    Text(L("Проверка релизов…"))
                        .font(.system(size: 13))
                        .foregroundColor(MeowPalette.textSecondary)
                    Spacer()
                }
            }

            if let rel = releases.selectedRelease, !rel.notes.isEmpty, engine.localModZipURL == nil {
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) { showNotes.toggle() }
                } label: {
                    HStack {
                        Text(L("Что нового"))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(MeowPalette.textSecondary)
                        Spacer()
                        Image(systemName: showNotes ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(MeowPalette.textTertiary)
                    }
                }
                if showNotes {
                    Text(rel.notes)
                        .font(.system(size: 12.5))
                        .foregroundColor(MeowPalette.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MeowPalette.surfaceSoft))
                }
            }

            Button {
                showModZipPicker = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "folder.badge.plus")
                    Text(L("Использовать локальный .zip"))
                }
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(MeowPalette.textTertiary)
            }
        }
        .meowCard(padding: 18, radius: 26)
    }

    private var sourceIPACard: some View {
        let remoteIPA = releases.bestRemoteTikTokIPA
        let hasLocal = engine.sourceIPAURL != nil
        let hasAuto = !hasLocal && remoteIPA != nil
        let ready = hasLocal || hasAuto
        return HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill((ready ? MeowPalette.success : MeowPalette.accent).opacity(0.16))
                    .frame(width: 44, height: 44)
                Image(systemName: hasLocal ? "checkmark.seal.fill" : (hasAuto ? "icloud.and.arrow.down.fill" : "plus.app.fill"))
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(ready ? MeowPalette.success : MeowPalette.accent)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(L("Исходный TikTok IPA"))
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(MeowPalette.textPrimary)
                if let name = engine.sourceIPAName {
                    Text(name)
                        .font(.system(size: 12.5))
                        .foregroundColor(MeowPalette.success)
                        .lineLimit(1)
                } else if let remote = remoteIPA {
                    let cached = releases.cachedTikTokIPAURL() != nil
                    let sizeStr = ByteCountFormatter.string(fromByteCount: remote.size, countStyle: .file)
                    Text("\(remote.name) · \(cached ? L("Скачан") : "GitHub (\(sizeStr))")")
                        .font(.system(size: 12.5))
                        .foregroundColor(MeowPalette.success)
                        .lineLimit(1)
                } else {
                    Text(L("Нужен расшифрованный TikTok .ipa или релиз на GitHub"))
                        .font(.system(size: 12.5))
                        .foregroundColor(MeowPalette.textSecondary)
                        .lineLimit(2)
                }
            }
            Spacer()
            if hasLocal && remoteIPA != nil {
                Button(L("Из GitHub")) {
                    engine.clearManualSourceIPA()
                }
                .font(.system(size: 12.5, weight: .bold))
                .foregroundColor(MeowPalette.accent)
            } else {
                Button(ready ? L("Заменить") : L("Выбрать TikTok .ipa")) {
                    showIPAPicker = true
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(MeowPalette.accent)
            }
        }
        .meowCard(padding: 15, radius: 22)
    }

    private var collapsibleOptionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) { showOptions.toggle() }
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(MeowPalette.accent.opacity(0.15))
                            .frame(width: 36, height: 36)
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(MeowPalette.accent)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Параметры сборки"))
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundColor(MeowPalette.textPrimary)
                        Text(engine.trollStorePreSigned ? "TrollStore · PreSigned" : (engine.fastZip ? L("Быстро (без сжатия)") : L("Сбалансировано")))
                            .font(.system(size: 12))
                            .foregroundColor(MeowPalette.textSecondary)
                    }
                    Spacer()
                    Image(systemName: showOptions ? "chevron.up" : "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(MeowPalette.textSecondary)
                }
            }
            .buttonStyle(.plain)

            if showOptions {
                Divider().background(MeowPalette.hairline)

                VStack(spacing: 11) {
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

                    Divider().background(MeowPalette.hairline)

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

                    Divider().background(MeowPalette.hairline)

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

                    Divider().background(MeowPalette.hairline)

                    HStack {
                        Text(L("Своя иконка приложения"))
                            .font(.system(size: 14))
                            .foregroundColor(MeowPalette.textPrimary)
                        Spacer()
                        if let icon = engine.customIconImage {
                            Image(uiImage: icon)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 30, height: 30)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            Button(L("Сбросить")) {
                                engine.customIconImage = nil
                            }
                            .font(.system(size: 13, weight: .bold))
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
        }
        .meowCard(padding: 15, radius: 22)
    }

    private var progressAndActionSection: some View {
        VStack(spacing: 14) {
            if engine.isBuilding {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(engine.stageLabel)
                            .font(.system(size: 14.5, weight: .bold, design: .rounded))
                            .foregroundColor(MeowPalette.textPrimary)
                        Spacer()
                        Text("\(Int(engine.progress * 100))%")
                            .font(.system(size: 15, weight: .heavy, design: .monospaced))
                            .foregroundColor(MeowPalette.accent)
                    }

                    ProgressView(value: engine.progress)
                        .tint(MeowPalette.accent)

                    HStack(spacing: 8) {
                        stagePill(L("Распаковка"), active: engine.progress >= 0.05, done: engine.progress >= 0.45)
                        stagePill(L("Патч"), active: engine.progress >= 0.45, done: engine.progress >= 0.57)
                        stagePill(L("Подпись"), active: engine.progress >= 0.57, done: engine.progress >= 0.71)
                        stagePill(L("Упаковка"), active: engine.progress >= 0.71, done: engine.progress >= 0.99)
                    }
                }
                .meowCard(padding: 16, radius: 22)
            }

            if let err = engine.lastError {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(MeowPalette.danger)
                    Text(err)
                        .font(.system(size: 13))
                        .foregroundColor(MeowPalette.textPrimary)
                    Spacer()
                }
                .meowCard(padding: 15, radius: 20)
            }

            if let built = engine.lastBuiltIPA {
                VStack(spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 22))
                            .foregroundColor(MeowPalette.success)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("Готово! IPA сохранён"))
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundColor(MeowPalette.textPrimary)
                            Text(built.lastPathComponent)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(MeowPalette.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                    Button {
                        shareURL = built
                    } label: {
                        Label(L("Поделиться / Установить"), systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(MeowPrimaryButtonStyle())
                }
                .meowCard(padding: 16, radius: 22)
            }

            let hasIPA = engine.sourceIPAURL != nil || releases.bestRemoteTikTokIPA != nil
            let canBuild = !engine.isBuilding && hasIPA && (engine.localModZipURL != nil || releases.selectedRelease != nil)
            Button {
                Task { await engine.buildIPA() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: engine.isBuilding ? "gearshape.2.fill" : "wand.and.stars")
                    Text(engine.isBuilding ? L("Сборка выполняется…") : L("Собрать MeowTok.ipa"))
                }
            }
            .buttonStyle(MeowPrimaryButtonStyle(disabled: !canBuild))
            .disabled(!canBuild)
        }
    }

    private func stagePill(_ title: String, active: Bool, done: Bool) -> some View {
        let color: Color = done ? MeowPalette.success : (active ? MeowPalette.accent : MeowPalette.textTertiary)
        return HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(active || done ? MeowPalette.textPrimary : MeowPalette.textTertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(Capsule().fill(color.opacity(active || done ? 0.14 : 0.06)))
    }
}
