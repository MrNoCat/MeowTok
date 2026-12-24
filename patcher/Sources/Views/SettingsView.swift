// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import SwiftUI

/// 1.3.0 (owner 26.11, Margy Store's settings): groups of rows with a round icon, a title, a line under it and a
/// switch or an arrow. Language, the certificate, updates, storage, the account, the beta channel, the log, about.
struct SettingsView: View {
    @EnvironmentObject var model: PatcherModel
    @EnvironmentObject var account: AccountStore
    @State private var sharingLog = false
    @State private var notify = UpdateNotifier.enabled
    @State private var used: Int64 = 0
    @State private var confirmClear = false
    @State private var open: Tab?
    @State private var languageOpen = false

    var body: some View {
        Pushed(title: T("Настройки")) {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    Group {
                    SettingsSection(T("Внешний вид"))
                    SettingsRow(icon: "character.bubble", title: T("Язык"), subtitle: model.language.nativeName, first: true, last: true) {
                        languageOpen = true
                    }

                    SettingsSection(T("Подпись"))
                    SettingsRow(icon: "checkmark.seal", title: T("Сертификат"),
                                subtitle: model.identity.map { $0.provision.teamName } ?? T("Не добавлен"), first: true, last: true) {
                        open = .signing
                    }

                    SettingsSection(T("Обновления"))
                    SettingsToggleRow(icon: "bell", title: T("Уведомлять о новых версиях"),
                                      subtitle: T("Патчер иногда проверяет, не вышла ли новая версия"), isOn: $notify, first: true)
                        .onChange(of: notify) { UpdateNotifier.enabled = $0 }
                    SettingsRow(icon: "arrow.clockwise", title: model.isLoadingFeed ? T("Ищу…") : T("Проверить сейчас"),
                                subtitle: model.updateCheckResult, last: true, chevron: false) {
                        Task { await model.checkForUpdates() }
                    }

                    }
                    Group {
                    SettingsSection(T("Хранилище"))
                    SettingsToggleRow(icon: "archivebox", title: T("Хранить скачанный TikTok"),
                                      subtitle: T("Тогда следующая сборка не будет качать его заново"), isOn: $model.keepTikTok, first: true)
                    SettingsRow(icon: "trash", title: T("Очистить скачанное"), subtitle: T("Занято %@", Format.bytes(used)),
                                last: true, chevron: false) {
                        if used > 0 && !model.phase.isBusy { confirmClear = true }
                    }

                    SettingsSection(T("Аккаунт"))
                    if let u = account.user {
                        Button { open = .account } label: {
                            HStack(spacing: 14) {
                                AvatarView(path: u.avatar, size: 44, fallback: u.handle)
                                VStack(alignment: .leading, spacing: 2) {
                                    NickText(text: u.nick, style: u.style, size: 17)
                                    Text("@\(u.handle)").font(Font2.rounded(14)).foregroundColor(Palette.muted)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.muted)
                            }
                            .settingsRowBackground(first: true, last: true)
                        }
                        .buttonStyle(.plain)
                    } else {
                        SettingsRow(icon: "person.crop.circle", title: T("Войти через TikTok"), first: true, last: true) { open = .account }
                    }

                    if model.betaRole != nil {
                        SettingsSection(T("Бета"))
                        SettingsRow(icon: "flask", title: T("Бета-сборки"),
                                    subtitle: model.betaRole == .admin ? T("Владелец") : T("Тестер: %@", model.betaName ?? "—"),
                                    first: true, last: true) { open = .beta }
                    }

                    }
                    Group {
                    SettingsSection(T("Помощь"))
                    SettingsRow(icon: "doc.text.magnifyingglass", title: T("Журнал сборки"),
                                subtitle: T("Пришли его, если сборка зависла или упала."), first: true, last: true, chevron: false) {
                        if FileManager.default.fileExists(atPath: BuildLog.url.path) { sharingLog = true }
                    }

                    SettingsSection(T("О приложении"))
                    HStack(spacing: 14) {
                        Brand.patcherIcon.resizable().scaledToFill()
                            .frame(width: 46, height: 46)
                            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .strokeBorder(Palette.sky.opacity(0.32), lineWidth: 1)
                            )
                        VStack(alignment: .leading, spacing: 3) {
                            Text("MeowPatcher \(Self.appVersion)").font(Font2.rounded(17, .bold)).foregroundColor(Palette.text)
                            Text("@m3owmeres · \(ReleaseSource.slug)").font(Font2.rounded(13.5)).foregroundColor(Palette.muted)
                        }
                        Spacer()
                    }
                    .settingsRowBackground(first: true, last: true)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
        }
        .background(
            ZStack {
                NavigationLink(isActive: $languageOpen) { LanguageView() } label: { EmptyView() }
                NavigationLink(tag: Tab.signing, selection: $open) { Pushed(title: T("Сертификат")) { SigningView() } } label: { EmptyView() }
                NavigationLink(tag: Tab.account, selection: $open) { AccountView() } label: { EmptyView() }
                NavigationLink(tag: Tab.beta, selection: $open) { Pushed(title: T("Бета")) { BetaView() } } label: { EmptyView() }
            }
            .hidden()
        )
        .onAppear { used = model.downloadedSize() }
        .onChange(of: model.phase.kind) { _ in used = model.downloadedSize() }
        .onChange(of: model.betaRole) { role in
            if role == nil && open == .beta { open = nil }
        }
        .sheet(isPresented: $sharingLog) { ShareSheet(items: [BuildLog.url]) }
        .confirmationDialog(T("Удалить скачанный TikTok и мод?"), isPresented: $confirmClear, titleVisibility: .visible) {
            Button(T("Очистить"), role: .destructive) {
                model.clearDownloads()
                used = model.downloadedSize()
            }
        }
    }

    static var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }
}

struct SettingsSection: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).font(Font2.rounded(13, .bold)).foregroundColor(Palette.sky)
            .textCase(.uppercase)
            .padding(.horizontal, 8).padding(.top, 18).padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// MeowTok-style rounded squircle icon badge for settings rows.
struct RowIcon: View {
    let name: String
    var tint: Color = Palette.sky

    var body: some View {
        Image(systemName: name).font(.system(size: 17, weight: .semibold)).foregroundColor(tint)
            .frame(width: 40, height: 40)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(tint.opacity(0.14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(tint.opacity(0.22), lineWidth: 1)
                    )
            )
            .accessibilityHidden(true)
    }
}

extension View {
    /// Rows of one group sit 3 pt apart; the group's outer corners are rounder than the inner ones,
    /// with a subtle MeowTok accent-tinted border.
    func settingsRowBackground(first: Bool, last: Bool) -> some View {
        padding(.horizontal, 15).padding(.vertical, 13)
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            .background(
                UnevenRect(top: first ? 24 : 8, bottom: last ? 24 : 8)
                    .fill(Palette.surface)
                    .overlay(
                        UnevenRect(top: first ? 24 : 8, bottom: last ? 24 : 8)
                            .stroke(Palette.accent.opacity(0.14), lineWidth: 0.9)
                    )
            )
            .padding(.bottom, last ? 0 : -2)
    }
}

/// Rounded rectangle with its own top and bottom radius (iOS 15 has no UnevenRoundedRectangle).
struct UnevenRect: Shape {
    let top: CGFloat
    let bottom: CGFloat

    func path(in r: CGRect) -> Path {
        let t = min(top, r.height / 2), b = min(bottom, r.height / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.minX + t, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - t, y: r.minY))
        p.addArc(center: CGPoint(x: r.maxX - t, y: r.minY + t), radius: t, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - b))
        p.addArc(center: CGPoint(x: r.maxX - b, y: r.maxY - b), radius: b, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX + b, y: r.maxY))
        p.addArc(center: CGPoint(x: r.minX + b, y: r.maxY - b), radius: b, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + t))
        p.addArc(center: CGPoint(x: r.minX + t, y: r.minY + t), radius: t, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        return p
    }
}

struct SettingsRow: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var first = false
    var last = false
    var chevron = true
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 14) {
                RowIcon(name: icon)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle).font(Font2.rounded(14)).foregroundColor(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                if chevron {
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.muted)
                }
            }
            .settingsRowBackground(first: first, last: last)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct SettingsToggleRow: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool
    var first = false
    var last = false

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: 14) {
                RowIcon(name: icon)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                    if let subtitle {
                        Text(subtitle).font(Font2.rounded(14)).foregroundColor(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .tint(Palette.accent)
        .settingsRowBackground(first: first, last: last)
    }
}

struct LanguageView: View {
    @EnvironmentObject var model: PatcherModel

    var body: some View {
        Pushed(title: T("Язык")) {
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(Array(AppLanguage.allCases.enumerated()), id: \.element) { i, lang in
                        Button {
                            guard lang != model.language else { return }
                            Haptics.selection()
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { model.language = lang }
                        } label: {
                            HStack {
                                Text(lang.nativeName).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                                Spacer()
                                if lang == model.language {
                                    Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundColor(Palette.sky)
                                }
                            }
                            .settingsRowBackground(first: i == 0, last: i == AppLanguage.allCases.count - 1)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(lang == model.language ? .isSelected : [])
                    }
                }
                .padding(16)
            }
        }
    }
}

/// The account page (owner 26.11, Margy Store's «Аккаунт»): signed out, what it is for and «Войти через TikTok»;
/// signed in, the profile, Telegram and «Выйти».
struct AccountView: View {
    @EnvironmentObject var account: AccountStore
    @EnvironmentObject var model: PatcherModel
    @State private var confirmLogout = false
    @State private var confirmUnlink = false

    var body: some View {
        Pushed(title: T("Аккаунт")) {
            ScrollView {
                if let u = account.user { signedIn(u) } else { signedOut }
            }
        }
        .task { await account.refresh() }
    }

    private var signedOut: some View {
        VStack(spacing: 14) {
            Brand.patcherIcon.resizable().scaledToFill()
                .frame(width: 108, height: 108)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .strokeBorder(Palette.sky.opacity(0.35), lineWidth: 1.2)
                )
                .shadow(color: Palette.accent.opacity(0.38), radius: 18, x: 0, y: 6)
                .padding(.top, 32)
                .accessibilityHidden(true)
            Text(T("Аккаунт MeowPatcher")).font(Font2.rounded(28, .bold)).foregroundColor(Palette.text)
                .multilineTextAlignment(.center)
            Text(T("Оценки, отзывы и Telegram в профиле."))
                .font(Font2.rounded(16)).foregroundColor(Palette.muted).multilineTextAlignment(.center)
            LoginButton().padding(.top, 10)
            Text(T("Вход через аккаунт TikTok в MeowTok. Аккаунт создаётся при первом входе."))
                .font(Font2.rounded(13)).foregroundColor(Palette.muted).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20)
    }

    private func signedIn(_ u: AccountUser) -> some View {
        VStack(spacing: 12) {
            AvatarView(path: u.avatar, size: 104, fallback: u.handle).padding(.top, 24)
            NickText(text: u.nick, style: u.style, size: 26)
            Text("@\(u.handle)").font(Font2.rounded(16)).foregroundColor(Palette.muted)
            if let b = u.style?.badges, !b.isEmpty { BadgeRow(badges: b, size: 26) }
            // 1.3.4: the beta opens by itself for a supporter / developer / the owner (a verified account).
            if model.betaRole != nil {
                Label(T("Бета-доступ открыт"), systemImage: "flask.fill")
                    .font(Font2.rounded(14, .semibold)).foregroundColor(Palette.success)
            } else if let hint = model.betaHint {
                Label(hint, systemImage: "checkmark.shield")
                    .font(Font2.rounded(13)).foregroundColor(Palette.warning)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 6) {
                SettingsSection("Telegram")
                if let tg = u.tg {
                    HStack(spacing: 14) {
                        RowIcon(name: "paperplane")
                        Text(tg.username.map { "@\($0)" } ?? tg.name ?? "Telegram")
                            .font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                        Spacer()
                        Button(T("Отвязать")) { confirmUnlink = true }
                            .buttonStyle(SecondaryButtonStyle(tint: Palette.danger))
                    }
                    .settingsRowBackground(first: true, last: false)
                    SettingsToggleRow(icon: "eye", title: T("Кнопка Telegram в профиле"),
                                      subtitle: u.hideTg ? T("Скрыта у всех: в патчере и в MeowTok.") : T("Видна всем в патчере и в твоём профиле в MeowTok."),
                                      isOn: Binding(get: { !u.hideTg }, set: { v in Task { await account.setHideTelegram(!v) } }),
                                      last: true)
                } else if account.linkingTelegram {
                    HStack(spacing: 14) {
                        ProgressView().tint(Palette.sky).frame(width: 44, height: 44)
                        Text(T("Подтверди привязку в боте")).font(Font2.rounded(16)).foregroundColor(Palette.muted)
                        Spacer()
                        Button(T("Отмена")) { account.linkingTelegram = false }
                            .buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
                    }
                    .settingsRowBackground(first: true, last: true)
                } else {
                    SettingsRow(icon: "paperplane", title: T("Привязать Telegram"),
                                subtitle: T("Откроется @m3owmeres"), first: true, last: true) {
                        Task { await account.linkTelegram() }
                    }
                }
                if let e = account.error {
                    Text(e).font(Font2.rounded(13)).foregroundColor(Palette.warning).padding(.horizontal, 8)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button(T("Выйти")) { confirmLogout = true }
                .buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
                .padding(.top, 16)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 40)
        .confirmationDialog(T("Выйти из аккаунта?"), isPresented: $confirmLogout, titleVisibility: .visible) {
            Button(T("Выйти"), role: .destructive) { account.logout() }
        }
        .confirmationDialog(T("Отвязать Telegram?"), isPresented: $confirmUnlink, titleVisibility: .visible) {
            Button(T("Отвязать"), role: .destructive) { Task { await account.unlinkTelegram() } }
        }
    }
}
