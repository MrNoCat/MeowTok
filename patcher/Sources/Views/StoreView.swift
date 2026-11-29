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
        HStack(spacing: 6) {
            Button { dismiss() } label: {
                Image(systemName: "arrow.left").font(.system(size: 20, weight: .semibold)).foregroundColor(Palette.text)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(T("Назад"))
            Text(title).font(Font2.rounded(24, .bold)).foregroundColor(Palette.text).lineLimit(1)
            Spacer()
            trailing()
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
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

/// With the bar hidden UIKit turns the back swipe off; keep it on whenever there is somewhere to go back to.
extension UINavigationController: UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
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
                VStack(spacing: 12) {
                    if let upd = model.patcherUpdate { PatcherUpdateBanner(release: upd) }
                    ForEach(shown) { p in
                        NavigationLink(tag: p.id, selection: $product) {
                            ProductView(product: p).navigationBarHidden(true)
                        } label: { ProductCard(product: p) }
                        .buttonStyle(.plain)
                    }
                    if shown.isEmpty {
                        Text(T("Ничего не нашлось.")).font(Font2.rounded(15)).foregroundColor(Palette.muted).padding(.top, 24)
                    }
                    TelegramCard()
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
        .navigationBarHidden(true)
        .onChange(of: route) { r in
            // «Обновить» from a notification, a beta build picked: MeowTok's page.
            if r == .patch { product = "meowtok"; route = nil }
        }
    }

    private var topBar: some View {
        HStack(spacing: 4) {
            if searching {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundColor(Palette.muted)
                    TextField(T("Поиск"), text: $query)
                        .font(Font2.rounded(17)).foregroundColor(Palette.text)
                        .focused($searchFocused)
                        .disableAutocorrection(true)
                    Button {
                        query = ""
                        withAnimation(.spring(response: 0.3)) { searching = false }
                    } label: {
                        Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).foregroundColor(Palette.muted)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(T("Закрыть поиск"))
                }
                .padding(.leading, 14)
                .background(Capsule().fill(Palette.surface2))
                .transition(.opacity)
            } else {
                Text("Meow Patcher").font(Font2.rounded(26, .heavy)).foregroundColor(Palette.text)
                Spacer()
                if model.isLoadingFeed { ProgressView().tint(Palette.sky).padding(.trailing, 4) }
                barButton("magnifyingglass", T("Поиск")) {
                    withAnimation(.spring(response: 0.3)) { searching = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { searchFocused = true }
                }
                Button { route = .account } label: {
                    Group {
                        if let u = account.user {
                            AvatarView(path: u.avatar, size: 30, fallback: u.handle)
                        } else {
                            Image(systemName: "person.crop.circle.fill").font(.system(size: 24)).foregroundColor(Palette.text)
                        }
                    }
                    .frame(width: 46, height: 46)
                }
                .accessibilityLabel(T("Аккаунт"))
                Button { route = .settings } label: {
                    Image(systemName: "gearshape.fill").font(.system(size: 20, weight: .semibold)).foregroundColor(Palette.text)
                        .frame(width: 46, height: 46)
                        .background(Circle().fill(Palette.surface2))
                }
                .accessibilityLabel(T("Настройки"))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 6)
        .frame(minHeight: 58)
    }

    private func barButton(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 20, weight: .semibold)).foregroundColor(Palette.text)
                .frame(width: 46, height: 46)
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
        Text(text).font(Font2.rounded(14, .medium))
            .foregroundColor(filled ? Palette.text : Palette.text.opacity(0.85))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Capsule().fill(filled ? Palette.accent.opacity(0.45) : Palette.surface2))
    }
}

struct ProductCard: View {
    @EnvironmentObject var model: PatcherModel
    let product: Product

    private var isMeowTok: Bool { product.kind == "meowtok" }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            ProductIcon(product: product, size: 76)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(product.name).font(Font2.rounded(22, .heavy)).foregroundColor(Palette.text).lineLimit(1)
                    if product.verified == true {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 17)).foregroundColor(Palette.accent)
                            .accessibilityLabel(T("Проверено"))
                    }
                }
                Text(product.author.name).font(Font2.rounded(15)).foregroundColor(Palette.muted).lineLimit(1)
                Text(product.localizedDescription).font(Font2.rounded(15)).foregroundColor(Palette.text.opacity(0.9))
                    .lineLimit(2)
                HStack(spacing: 8) {
                    if let r = product.rating, r.count > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "star.fill").font(.system(size: 13)).foregroundColor(Palette.warning)
                            Text(Format.rating(r.avg)).font(Font2.rounded(15, .medium)).foregroundColor(Palette.text)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(T("Оценка %@ из 5", Format.rating(r.avg)))
                    }
                    if isMeowTok, let v = model.latest?.baseVersion { Chip(text: v) }
                    if isMeowTok && model.updateAvailable {
                        Chip(text: T("обновление"), filled: true)
                    } else if isMeowTok && model.lastInstall != nil {
                        Chip(text: T("установлено"), filled: true)
                    }
                }
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Palette.surface))
        .contentShape(Rectangle())
    }
}

struct TelegramCard: View {
    var body: some View {
        Link(destination: URL(string: "https://t.me/MeowTok_Mod")!) {
            HStack(spacing: 16) {
                Image(systemName: "paperplane.fill").font(.system(size: 22, weight: .semibold)).foregroundColor(Palette.onSky)
                    .frame(width: 56, height: 56).background(Circle().fill(Palette.sky))
                VStack(alignment: .leading, spacing: 3) {
                    Text(T("Канал в Telegram")).font(Font2.rounded(18, .bold)).foregroundColor(Palette.text)
                    Text(T("Новости и обновления: @m3owmeres")).font(Font2.rounded(15)).foregroundColor(Palette.text.opacity(0.85))
                }
                Spacer(minLength: 0)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Palette.accent.opacity(0.28)))
        }
    }
}
