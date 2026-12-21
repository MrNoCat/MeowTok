// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import SwiftUI
import UIKit

struct ProductIcon: View {
    let product: Product
    var size: CGFloat = 64

    var body: some View {
        Group {
            if product.kind == "meowtok" {
                Brand.logo.resizable().scaledToFill()
            } else if let url = AccountAPI.absolute(product.icon) {
                AsyncImage(url: url) { phase in
                    if let img = phase.image { img.resizable().scaledToFill() } else { Palette.surface2 }
                }
            } else {
                Palette.surface2
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct PatcherUpdateBanner: View {
    let release: GHRelease

    var body: some View {
        Link(destination: release.patcherIPA?.browserDownloadUrl ?? release.htmlUrl) {
            HStack(spacing: 12) {
                SparkIcon(systemName: "arrow.up.circle.fill", size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(T("Новый MeowPatcher %@", release.patcherVersion ?? "")).font(Font2.rounded(16, .semibold)).foregroundColor(Palette.text)
                    Text(T("Скачай IPA и переподпиши")).font(Font2.rounded(13)).foregroundColor(Palette.muted)
                }
                Spacer()
                Image(systemName: "arrow.up.right").foregroundColor(Palette.sky)
            }
            .card(padding: 14, fill: Palette.accent.opacity(0.18))
        }
    }
}

// MARK: - Product page

struct ProductView: View {
    @EnvironmentObject var model: PatcherModel
    @EnvironmentObject var account: AccountStore
    let product: Product

    @State private var choosing = false
    @State private var chosen: BuildMode?
    @State private var notesExpanded = false
    @State private var showOptions = false
    @State private var pickingPhoto = false
    @State private var inputError: String?
    @State private var author: PublicUser?
    @State private var showAuthor = false

    private var isMeowTok: Bool { product.kind == "meowtok" }

    var body: some View {
        VStack(spacing: 0) {
        ScreenHeader(title: product.name) {
            if model.isLoadingFeed { ProgressView().tint(Palette.sky).padding(.trailing, 12) }
        }
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    Color.clear.frame(height: 0).id("top")
                    if let upd = model.patcherUpdate { PatcherUpdateBanner(release: upd) }
                    hero
                    if isMeowTok {
                        if model.phase != .idle {
                            ProgressCard().transition(.scale(scale: 0.96).combined(with: .opacity))
                        }
                        downloadButton
                        localTikTokCard
                        notices
                    }
                    aboutCard
                    links
                    if isMeowTok {
                        whatsNew
                        optionsCard
                    }
                    ReviewsSection(product: product)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 40)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: model.phase.kind)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: model.versionStatus)
            }
            .refreshable {
                await model.refresh()
                await account.loadReviews(product.id)
            }
            .onChange(of: model.phase.kind) { kind in
                guard kind != -1 else { return }
                withAnimation(.spring(response: 0.5, dampingFraction: 0.9)) { proxy.scrollTo("top", anchor: .top) }
            }
        }
        }
        .background(Backdrop())
        .task {
            await account.loadReviews(product.id)
            if let uid = product.author.uid { author = await account.person(uid) }
        }
        .sheet(isPresented: $choosing, onDismiss: {
            // The next sheet (the export question) can open only after this one is gone.
            guard let m = chosen else { return }
            chosen = nil
            if m == .jailbreak { model.requestJailbreak() } else { model.requestBuild(m) }
        }) {
            DownloadSheet(chosen: $chosen).environmentObject(model)
        }
        .sheet(isPresented: Binding(get: { model.pendingExport != nil }, set: { if !$0 { model.pendingExport = nil } })) {
            ExportMethodSheet().environmentObject(model)
        }
        .sheet(isPresented: $showAuthor) { if let author { ProfileSheet(user: author) } }
        .sheet(isPresented: $pickingPhoto) {
            PhotoPicker { data in
                pickingPhoto = false
                guard let data else { return }
                do { try model.setCustomIcon(data); Haptics.success() } catch { inputError = error.localizedDescription }
            }
        }
    }

    private var hero: some View {
        HStack(alignment: .center, spacing: 16) {
            ProductIcon(product: product, size: 88)
                .shadow(color: Palette.accent.opacity(0.36), radius: 14, x: 0, y: 4)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(product.name).font(Font2.rounded(27, .heavy)).foregroundColor(Palette.text)
                    if product.verified == true {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 18)).foregroundColor(Palette.sky)
                    }
                }
                Button {
                    if author != nil { Haptics.selection(); showAuthor = true }
                } label: {
                    HStack(spacing: 6) {
                        AvatarView(path: author?.avatar, size: 22, fallback: product.author.name)
                        if let a = author {
                            NickText(text: a.nick, style: a.style, size: 15)
                        } else {
                            Text(product.author.name).font(Font2.rounded(15, .semibold)).foregroundColor(Palette.muted)
                        }
                        if let b = author?.style?.badges, !b.isEmpty { BadgeRow(badges: b, size: 16, limit: 4) }
                    }
                    .frame(minHeight: 28)
                }
                .buttonStyle(.plain)
                HStack(spacing: 6) {
                    let r = account.reviews[product.id]?.summary ?? product.rating ?? .empty
                    if r.count > 0 {
                        Pill(text: "\(Format.rating(r.avg)) · \(r.count)", icon: "star.fill", tint: Palette.warning)
                    }
                    if isMeowTok, let v = model.selectedRelease?.baseVersion {
                        Pill(text: "v\(v)", icon: "sparkles", tint: Palette.sky)
                    }
                    if isMeowTok {
                        Pill(text: "TikTok \(model.modTarget)", tint: Palette.accent)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .card(padding: 16, highlighted: true)
    }

    // MARK: Download

    /// 1.3.2 (owner: «если у тебя и так скачана и выбрана последняя версия, вместо «Скачать» написано «Переустановить»»).
    private var downloadTitle: String {
        guard let r = model.selectedRelease else { return T("Скачать") }
        if model.isInstalled(r) { return T("Переустановить") }
        if model.betaPick != nil { return T("Скачать %@", r.baseVersion) }
        if model.updateAvailable { return T("Обновить") }
        return T("Скачать")
    }

    private var downloadIcon: String {
        guard let r = model.selectedRelease else { return "arrow.down.circle.fill" }
        if model.isInstalled(r) { return "arrow.clockwise.circle.fill" }
        return model.updateAvailable ? "arrow.down.app.fill" : "arrow.down.circle.fill"
    }

    @ViewBuilder private var downloadButton: some View {
        if model.selectedRelease == nil {
            if let err = model.feedError {
                VStack(alignment: .leading, spacing: 10) {
                    Label(err, systemImage: "exclamationmark.icloud")
                        .font(Font2.rounded(13)).foregroundColor(Palette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(T("Проверить ещё раз")) { Task { await model.refresh() } }
                        .buttonStyle(SecondaryButtonStyle())
                }
                .card()
            } else {
                HStack(spacing: 10) {
                    ProgressView().tint(Palette.sky)
                    Text(T("Загружаю версии…")).font(Font2.rounded(15)).foregroundColor(Palette.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            }
        } else {
            Button {
                Haptics.tap()
                choosing = true
            } label: {
                Label(downloadTitle, systemImage: downloadIcon)
            }
            .buttonStyle(PrimaryButtonStyle(enabled: !model.phase.isBusy))
            .disabled(model.phase.isBusy)
        }
    }

    @ViewBuilder private var localTikTokCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                SparkIcon(systemName: model.tiktok != nil ? "checkmark.circle.fill" : "doc.badge.plus", size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    if let t = model.tiktok {
                        Text(T("Выбран TikTok %@", t.version ?? "")).font(Font2.rounded(15, .semibold)).foregroundColor(Palette.text)
                        Text("\(t.name) · \(Format.bytes(t.size))").font(Font2.rounded(12)).foregroundColor(Palette.muted).lineLimit(1)
                    } else if model.tiktokAsset != nil {
                        Text(T("TikTok скачается с сервера")).font(Font2.rounded(15, .semibold)).foregroundColor(Palette.text)
                        Text(T("Или выбери свой файл из Файлов")).font(Font2.rounded(12)).foregroundColor(Palette.muted)
                    } else {
                        Text(T("Свой файл TikTok.ipa")).font(Font2.rounded(15, .semibold)).foregroundColor(Palette.text)
                        Text(T("Выбери расшифрованный IPA из Файлов")).font(Font2.rounded(12)).foregroundColor(Palette.muted)
                    }
                }
                Spacer(minLength: 8)
                Button(model.tiktok != nil ? T("Заменить") : T("Выбрать")) {
                    Haptics.tap()
                    model.requestImport(.tiktok)
                }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(model.phase.isBusy)
            }
        }
        .card(padding: 14)
    }

    @ViewBuilder private var notices: some View {
        if let r = model.selectedRelease, model.isRevoked(r) {
            Label(T("Эта версия отключена: мод в ней не работает."), systemImage: "nosign")
                .font(Font2.rounded(13, .medium)).foregroundColor(Palette.danger)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        if model.betaPick != nil {
            notice(T("Выбрана бета-версия."), icon: "flask.fill", button: T("Обычная версия")) { model.clearBetaPick() }
        }
    }

    private func notice(_ text: String, icon: String, button: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Label(text, systemImage: icon).font(Font2.rounded(13)).foregroundColor(Palette.warning)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(button, action: action).buttonStyle(SecondaryButtonStyle()).disabled(model.phase.isBusy)
        }
    }

    // MARK: About

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(T("Описание")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
            Text(product.localizedDescription).font(Font2.rounded(15)).foregroundColor(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }

    private func safeExternalURL(_ raw: String?, allowTelegram: Bool = false) -> URL? {
        guard let raw, let url = URL(string: raw), let scheme = url.scheme?.lowercased() else { return nil }
        if scheme == "https", let host = url.host, !host.isEmpty { return url }
        if allowTelegram && scheme == "tg" { return url }
        return nil
    }

    private var links: some View {
        HStack(spacing: 10) {
            if let url = safeExternalURL(product.telegram, allowTelegram: true) { linkButton("Telegram", icon: "paperplane.fill", url) }
            if let url = safeExternalURL(product.source) { linkButton(T("Исходный код"), icon: "chevron.left.forwardslash.chevron.right", url) }
            Spacer(minLength: 0)
        }
    }

    private func linkButton(_ title: String, icon: String, _ url: URL) -> some View {
        Link(destination: url) {
            Label(title, systemImage: icon)
                .font(Font2.rounded(15, .semibold)).foregroundColor(Palette.sky)
                .padding(.horizontal, 16).frame(minHeight: 44)
                .overlay(Capsule().strokeBorder(Palette.sky.opacity(0.5), lineWidth: 1.2))
        }
    }

    // MARK: What's new / versions

    /// Owner 26.11: «чендж лог по кнопке раскрывается» — the whole list is hidden until the header is tapped.
    @ViewBuilder private var whatsNew: some View {
        if let r = model.selectedRelease, !r.localizedNotes.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { notesExpanded.toggle() }
                } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(T("Что нового")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                            Text([r.title, Format.date(r.publishedAt)].joined(separator: " · "))
                                .font(Font2.rounded(13)).foregroundColor(Palette.muted).lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.sky)
                            .rotationEffect(.degrees(notesExpanded ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if notesExpanded {
                    Text(r.localizedNotes).font(Font2.rounded(14)).foregroundColor(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .transition(.opacity)
                    CopyNotesButton(text: r.localizedNotes)
                        .font(Font2.rounded(13, .semibold)).foregroundColor(Palette.sky)
                        .buttonStyle(.plain)
                }
            }
            .card()
        }
    }

    private var optionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            disclosure(T("Параметры установки"), icon: "slider.horizontal.3", open: $showOptions)
            if showOptions {
                OptionsCard(pickPhoto: { pickingPhoto = true })
                if let inputError {
                    Label(inputError, systemImage: "exclamationmark.triangle.fill")
                        .font(Font2.rounded(13)).foregroundColor(Palette.danger)
                }
            }
        }
        .card()
    }

    private func disclosure(_ title: String, icon: String, open: Binding<Bool>) -> some View {
        Button {
            Haptics.selection()
            withAnimation(.spring()) { open.wrappedValue.toggle() }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).foregroundColor(Palette.sky)
                Text(title).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                Spacer()
                Image(systemName: "chevron.down").rotationEffect(.degrees(open.wrappedValue ? 180 : 0)).foregroundColor(Palette.muted)
            }
            .frame(minHeight: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Download: the way to install

struct DownloadSheet: View {
    @EnvironmentObject var model: PatcherModel
    @Environment(\.dismiss) private var dismiss
    @Binding var chosen: BuildMode?

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(T("Как установить")).font(Font2.rounded(22, .heavy)).foregroundColor(Palette.text)
                        Spacer()
                        Button { Haptics.selection(); dismiss() } label: {
                            Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundColor(Palette.muted)
                                .frame(width: 32, height: 32)
                                .background(Circle().fill(Palette.surface2))
                        }
                        .accessibilityLabel(T("Закрыть"))
                    }
                    .padding(.top, 20)
                    if let r = model.selectedRelease {
                        Text(tiktokLine(r)).font(Font2.rounded(13)).foregroundColor(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    method(.install, icon: "checkmark.seal.fill", title: T("С сертификатом"),
                           detail: T("Подпишет и сразу установит. Нужен свой .p12 и профиль."), blocker: model.installBlocker)
                    if model.identity == nil {
                        Button {
                            dismiss()
                            model.openTab = .signing
                        } label: { Label(T("Добавить сертификат"), systemImage: "plus.circle") }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                    method(.export, icon: "doc.zipper", title: T("IPA без подписи"),
                           detail: T("Для AltStore, SideStore, eSign, Feather или TrollStore."), blocker: model.exportBlocker)
                    method(.jailbreak, icon: "terminal.fill", title: T("Джейлбрейк"),
                           detail: T("Для Dopamine: патчер ставит мод сам, без TrollStore и без ошибки 175."), blocker: model.jailbreakBlocker)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 30)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func tiktokLine(_ r: GHRelease) -> String {
        let base = r.title
        guard let a = model.resolvedTikTokAsset(for: r) else { return base }
        return model.hasTikTokForSelected
            ? T("%@ · TikTok %@ уже скачан", base, model.modTarget)
            : T("%@ · TikTok %@ скачается при сборке (%@)", base, model.modTarget, Format.bytes(a.size))
    }

    private func method(_ m: BuildMode, icon: String, title: String, detail: String, blocker: String?) -> some View {
        let ok = blocker == nil && !model.phase.isBusy
        return Button {
            guard ok else { return }
            Haptics.tap()
            chosen = m
            dismiss()
        } label: {
            HStack(spacing: 14) {
                SparkIcon(systemName: icon, size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(Font2.rounded(17, .semibold)).foregroundColor(ok ? Palette.text : Palette.muted)
                    Text(blocker ?? detail).font(Font2.rounded(13)).foregroundColor(blocker == nil ? Palette.muted : Palette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundColor(Palette.muted)
            }
            .card(padding: 14)
            .opacity(ok ? 1 : 0.6)
        }
        .buttonStyle(.plain)
        .disabled(!ok)
    }
}

/// «Копировать чендж-лог» (1.2.0): the notes as shown (in the patcher's language) to the clipboard.
struct CopyNotesButton: View {
    let text: String
    @State private var copied = false

    var body: some View {
        Button {
            UIPasteboard.general.string = text
            Haptics.success()
            withAnimation(.spring()) { copied = true }
            Task {
                try? await Task.sleep(nanoseconds: 1_600_000_000)
                withAnimation(.spring()) { copied = false }
            }
        } label: {
            Label(copied ? T("Скопировано") : T("Копировать"), systemImage: copied ? "checkmark" : "doc.on.doc")
        }
    }
}

enum Markdown {
    /// **bold** in translated strings (a plain String passed to Text is shown verbatim).
    static func attributed(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(s)
    }
}
