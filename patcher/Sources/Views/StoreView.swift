// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import SwiftUI
import UIKit

// 1.3.0 (owner 26.11, screenshots of Margy Store): the patcher opens on a store. A top bar with the name, search,
// account and settings; product cards (icon, name, author, two lines of description, rating, version, «установлено»);
// the Telegram channel at the bottom. Every other screen is pushed over it with a «←» header.

/// «← Title» like the reference; the swipe from the left edge still goes back (see the extension below).
struct ScreenHeader<Trailing: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 10) {
            Button { Haptics.selection(); dismiss() } label: {
                Image(systemName: "arrow.left").font(.system(size: 18, weight: .bold)).foregroundColor(Palette.text)
                    .frame(width: 40, height: 40)
                    .background(
                        Circle()
                            .fill(Palette.surface2)
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                    )
            }
            .accessibilityLabel(T("Назад"))
            Text(title).font(Font2.rounded(24, .bold)).foregroundColor(Palette.text).lineLimit(1)
            Spacer()
            trailing()
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String) { self.init(title: title, trailing: { EmptyView() }) }
}

/// A pushed screen: our own header, no system bar, the page background.
struct Pushed<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: title)
            content()
        }
        .background(Backdrop())
        .navigationBarHidden(true)
    }
}

/// Safely re-enables the edge-back swipe when `.navigationBarHidden(true)` is used,
/// without overriding `UINavigationController.viewDidLoad` (which clobbers UIKit internals on iOS 17–26).
private struct InteractivePopEnabler: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ vc: Controller, context: Context) { vc.attachIfNeeded() }
    static func dismantleUIViewController(_ vc: Controller, coordinator: ()) { vc.detach() }

    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        private weak var attachedNav: UINavigationController?

        func detach() {
            if attachedNav?.interactivePopGestureRecognizer?.delegate === self {
                attachedNav?.interactivePopGestureRecognizer?.delegate = nil
            }
            attachedNav = nil
        }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            if parent == nil { detach() } else { attachIfNeeded() }
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            attachIfNeeded()
        }

        func attachIfNeeded() {
            guard let nav = navigationController, attachedNav !== nav else { return }
            attachedNav = nav
            nav.interactivePopGestureRecognizer?.isEnabled = true
            nav.interactivePopGestureRecognizer?.delegate = self
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let nav = attachedNav, gestureRecognizer === nav.interactivePopGestureRecognizer else { return true }
            return nav.viewControllers.count > 1 && nav.transitionCoordinator == nil
        }
    }
}

struct StoreView: View {
    @EnvironmentObject var model: PatcherModel
    @EnvironmentObject var account: AccountStore
    @Binding var route: Tab?
    @State private var product: String?
    @State private var searching = false
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var shown: [Product] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return account.products }
        return account.products.filter {
            $0.name.lowercased().contains(q) || $0.author.name.lowercased().contains(q) || $0.localizedDescription.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(spacing: 14) {
                    if let upd = model.patcherUpdate { PatcherUpdateBanner(release: upd) }
                    if !searching { bentoQuickGrid }
                    ForEach(shown) { p in
                        NavigationLink(tag: p.id, selection: $product) {
                            ProductView(product: p).navigationBarHidden(true)
                        } label: { ProductCard(product: p) }
                        .buttonStyle(.plain)
                    }
                    if shown.isEmpty {
                        Text(T("Ничего не нашлось.")).font(Font2.rounded(15)).foregroundColor(Palette.muted).padding(.top, 24)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .refreshable {
                await model.refresh()
                await account.loadProducts()
            }
            links
        }
        .background(Backdrop())
        .background(InteractivePopEnabler().frame(width: 0, height: 0))
        .navigationBarHidden(true)
        .onChange(of: route) { r in
            if r == .patch {
                // «Обновить» from a notification, a beta build picked: clear search & pop previous route first.
                query = ""
                searching = false
                route = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { product = "meowtok" }
            } else if r != nil && product != nil {
                // Prevent two active root NavigationLinks simultaneously on iOS 15-18 stack NavigationView.
                let target = r
                product = nil
                route = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { route = target }
            }
        }
    }

    /// MeowTok-style Bento quick-status row: 1-tap access to Certificate & TikTok IPA status.
    private var bentoQuickGrid: some View {
        HStack(spacing: 12) {
            Button {
                Haptics.selection()
                route = .signing
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        SquircleIcon(
                            systemName: "checkmark.seal.fill",
                            size: 36,
                            tint: model.identity.map { $0.isExpired ? Palette.warning : Palette.success } ?? Palette.sky
                        )
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundColor(Palette.muted)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(T("Сертификат")).font(Font2.rounded(15, .bold)).foregroundColor(Palette.text).lineLimit(1)
                        Text(model.identity.map { $0.provision.teamName } ?? T("Не добавлен"))
                            .font(Font2.rounded(12.5, .medium))
                            .foregroundColor(model.identity.map { $0.isExpired ? Palette.warning : Palette.success } ?? Palette.muted)
                            .lineLimit(1)
                    }
                }
                .card(padding: 14)
            }
            .buttonStyle(.plain)

            Button {
                Haptics.selection()
                model.requestImport(.tiktok)
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        SquircleIcon(
                            systemName: model.tiktok != nil ? "checkmark.circle.fill" : "doc.badge.plus",
                            size: 36,
                            tint: model.tiktok != nil ? Palette.success : Palette.accent
                        )
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundColor(Palette.muted)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("TikTok IPA").font(Font2.rounded(15, .bold)).foregroundColor(Palette.text).lineLimit(1)
                        Text(model.hasTikTokForSelected
                             ? (model.tiktok?.version ?? model.modTarget)
                             : (model.tiktokAsset != nil ? model.modTarget : (model.tiktok.map { $0.version ?? $0.name } ?? T("Выбрать"))))
                            .font(Font2.rounded(12.5, .medium))
                            .foregroundColor(model.tiktok != nil ? Palette.success : Palette.muted)
                            .lineLimit(1)
                    }
                }
                .card(padding: 14)
            }
            .buttonStyle(.plain)
            .disabled(model.phase.isBusy)
        }
    }

    private var topBar: some View {
        HStack(spacing: 7) {
            if searching {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundColor(Palette.sky)
                    TextField(T("Поиск"), text: $query)
                        .font(Font2.rounded(16)).foregroundColor(Palette.text)
                        .focused($searchFocused)
                        .disableAutocorrection(true)
                    Button {
                        query = ""
                        withAnimation(.spring(response: 0.3)) { searching = false }
                    } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 18)).foregroundColor(Palette.muted)
                            .frame(width: 36, height: 36)
                    }
                    .accessibilityLabel(T("Закрыть поиск"))
                }
                .padding(.leading, 14)
                .background(
                    Capsule()
                        .fill(Palette.surface2)
                        .overlay(Capsule().strokeBorder(Palette.accent.opacity(0.35), lineWidth: 1))
                )
                .transition(.opacity)
            } else {
                HStack(spacing: 9) {
                    Brand.patcherIcon.resizable().scaledToFill()
                        .frame(width: 34, height: 34)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Palette.sky.opacity(0.38), lineWidth: 1)
                        )
                        .shadow(color: Palette.accent.opacity(0.35), radius: 8, x: 0, y: 2)
                    Text("MeowPatcher")
                        .font(Font2.rounded(20, .heavy))
                        .foregroundColor(Palette.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .allowsTightening(true)
                        .layoutPriority(1)
                }
                Spacer(minLength: 4)
                if model.isLoadingFeed { ProgressView().tint(Palette.sky).scaleEffect(0.85).padding(.trailing, 2) }
                barButton("magnifyingglass", T("Поиск")) {
                    withAnimation(.spring(response: 0.3)) { searching = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { searchFocused = true }
                }
                Button { Haptics.selection(); route = .account } label: {
                    Group {
                        if let u = account.user {
                            AvatarView(path: u.avatar, size: 28, fallback: u.handle)
                        } else {
                            Image(systemName: "person.crop.circle.fill").font(.system(size: 18)).foregroundColor(Palette.text)
                        }
                    }
                    .frame(width: 36, height: 36)
                    .background(
                        Circle()
                            .fill(Palette.surface2)
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                    )
                }
                .accessibilityLabel(T("Аккаунт"))
                Button { Haptics.selection(); route = .settings } label: {
                    Image(systemName: "gearshape.fill").font(.system(size: 16.5, weight: .semibold)).foregroundColor(Palette.sky)
                        .frame(width: 36, height: 36)
                        .background(
                            Circle()
                                .fill(Palette.surface2)
                                .overlay(Circle().strokeBorder(Palette.accent.opacity(0.24), lineWidth: 1))
                        )
                }
                .accessibilityLabel(T("Настройки"))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .frame(minHeight: 52)
    }

    private func barButton(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button { Haptics.selection(); action() } label: {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundColor(Palette.text)
                .frame(width: 36, height: 36)
                .background(
                    Circle()
                        .fill(Palette.surface2)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                )
        }
        .accessibilityLabel(label)
    }

    /// The screens of the top bar (and of openTab): pushed from here.
    private var links: some View {
        ZStack {
            NavigationLink(tag: Tab.settings, selection: $route) { SettingsView() } label: { EmptyView() }
            NavigationLink(tag: Tab.account, selection: $route) { AccountView() } label: { EmptyView() }
            NavigationLink(tag: Tab.signing, selection: $route) { Pushed(title: T("Сертификат")) { SigningView() } } label: { EmptyView() }
            NavigationLink(tag: Tab.beta, selection: $route) { Pushed(title: T("Бета")) { BetaView() } } label: { EmptyView() }
        }
        .frame(width: 0, height: 0)
        .hidden()
    }
}

struct Chip: View {
    let text: String
    var filled = false

    var body: some View {
        Text(text).font(Font2.rounded(12.5, .semibold))
            .foregroundColor(filled ? Palette.onSky : Palette.sky)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(filled ? Palette.sky : Palette.accent.opacity(0.16))
                    .overlay(Capsule().strokeBorder(Palette.sky.opacity(filled ? 0 : 0.25), lineWidth: 0.8))
            )
    }
}

struct ProductCard: View {
    @EnvironmentObject var model: PatcherModel
    let product: Product

    private var isMeowTok: Bool { product.kind == "meowtok" }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            ProductIcon(product: product, size: 74)
                .shadow(color: Palette.accent.opacity(0.28), radius: 10, x: 0, y: 3)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(product.name).font(Font2.rounded(21, .heavy)).foregroundColor(Palette.text).lineLimit(1)
                    if product.verified == true {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 16)).foregroundColor(Palette.sky)
                            .accessibilityLabel(T("Проверено"))
                    }
                }
                Text(product.author.name).font(Font2.rounded(13.5, .medium)).foregroundColor(Palette.muted).lineLimit(1)
                Text(product.localizedDescription).font(Font2.rounded(14)).foregroundColor(Palette.text.opacity(0.86))
                    .lineLimit(2)
                HStack(spacing: 6) {
                    if let r = product.rating, r.count > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "star.fill").font(.system(size: 12)).foregroundColor(Palette.warning)
                            Text(Format.rating(r.avg)).font(Font2.rounded(13.5, .semibold)).foregroundColor(Palette.text)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(T("Оценка %@ из 5", Format.rating(r.avg)))
                    }
                    if isMeowTok, let v = model.latest?.baseVersion { Chip(text: "v\(v)") }
                    if isMeowTok && model.updateAvailable {
                        Chip(text: T("обновление"), filled: true)
                    } else if isMeowTok && model.lastInstall != nil {
                        Chip(text: T("установлено"), filled: true)
                    }
                }
                .padding(.top, 4)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundColor(Palette.muted)
        }
        .card(padding: 16, highlighted: isMeowTok && model.updateAvailable)
        .contentShape(Rectangle())
    }
}
