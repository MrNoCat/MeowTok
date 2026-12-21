// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import SwiftUI
import UIKit

extension Color {
    /// "#RRGGBB" from the server.
    init?(hexString s: String) {
        guard s.count == 7, s.hasPrefix("#"), let v = UInt32(s.dropFirst(), radix: 16) else { return nil }
        self.init(hex: v)
    }
}

struct AvatarView: View {
    let path: String?
    var size: CGFloat = 44
    var fallback: String = ""

    var body: some View {
        ZStack {
            Circle().fill(Palette.surface2)
            if let url = AccountAPI.absolute(path) {
                AsyncImage(url: url) { phase in
                    if let img = phase.image { img.resizable().scaledToFill() } else { initials }
                }
            } else {
                initials
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    private var initials: some View {
        Text(String(fallback.prefix(1)).uppercased())
            .font(Font2.rounded(size * 0.42, .bold)).foregroundColor(Palette.muted)
    }
}

/// The nickname in the colours MeowTok gives it (the gradient of the newest badge, or the user's own colour).
struct NickText: View {
    let text: String
    let style: UserStyle?
    var size: CGFloat = 17

    var body: some View {
        let label = Text(text).font(Font2.rounded(size, .bold)).lineLimit(1)
        if let n = style?.nick, n.count == 2, let a = Color(hexString: n[0]), let b = Color(hexString: n[1]) {
            label.foregroundColor(.clear)
                .overlay(LinearGradient(colors: [a, b], startPoint: .leading, endPoint: .trailing).mask(label))
        } else {
            label.foregroundColor(Palette.text)
        }
    }
}

struct BadgeChip: View {
    let badge: BadgeInfo
    var size: CGFloat = 22

    var body: some View {
        let a = Color(hexString: badge.c.first ?? "") ?? Palette.sky
        let b = Color(hexString: badge.c.last ?? "") ?? Palette.accent
        ZStack {
            Spark().fill(LinearGradient(colors: [a, b], startPoint: .topLeading, endPoint: .bottomTrailing))
            if let url = AccountAPI.absolute(badge.img) {
                AsyncImage(url: url) { phase in
                    if let img = phase.image { img.resizable().scaledToFit().padding(size * 0.16) } else { symbol }
                }
            } else {
                symbol
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(BadgeNames.title(badge.title))
    }

    private var symbol: some View {
        Image(systemName: UIImage(systemName: badge.symbol) != nil ? badge.symbol : "seal.fill")
            .font(.system(size: size * 0.46, weight: .bold)).foregroundColor(Color(hex: 0x0F1622).opacity(0.85))
    }
}

struct BadgeRow: View {
    let badges: [BadgeInfo]
    var size: CGFloat = 22
    var limit = 8

    var body: some View {
        HStack(spacing: 4) {
            ForEach(badges.prefix(limit)) { BadgeChip(badge: $0, size: size) }
            if badges.count > limit {
                Text("+\(badges.count - limit)").font(Font2.rounded(12, .semibold)).foregroundColor(Palette.muted)
            }
        }
    }
}

struct Stars: View {
    let value: Double
    var size: CGFloat = 13

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { i in
                Image(systemName: value >= Double(i) - 0.25 ? "star.fill" : value >= Double(i) - 0.75 ? "star.leadinghalf.filled" : "star")
                    .font(.system(size: size, weight: .semibold))
                    .foregroundColor(Palette.warning)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(T("Оценка %@ из 5", Format.rating(value)))
    }
}

/// Someone's profile: from a review, or the author of a product.
struct ProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    let user: PublicUser

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    HStack {
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 28)).foregroundColor(Palette.muted)
                        }
                        .accessibilityLabel(T("Закрыть"))
                    }
                    AvatarView(path: user.avatar, size: 96, fallback: user.handle)
                    NickText(text: user.nick, style: user.style, size: 24)
                    Text("@\(user.handle)").font(Font2.rounded(15)).foregroundColor(Palette.muted)
                    if let b = user.style?.badges, !b.isEmpty {
                        VStack(spacing: 8) {
                            ForEach(b) { badge in
                                HStack(spacing: 10) {
                                    BadgeChip(badge: badge, size: 28)
                                    Text(BadgeNames.title(badge.title)).font(Font2.rounded(15, .medium)).foregroundColor(Palette.text)
                                    Spacer()
                                }
                            }
                        }
                        .card(padding: 14)
                    }
                    if let rawTg = user.tg {
                        let handle = rawTg.hasPrefix("@") ? String(rawTg.dropFirst()) : rawTg
                        let valid = handle.count >= 3 && handle.count <= 64 && handle.unicodeScalars.allSatisfy {
                            let v = $0.value
                            return (v >= 48 && v <= 57) || (v >= 65 && v <= 90) || (v >= 97 && v <= 122) || v == 95
                        }
                        if valid, let url = URL(string: "https://t.me/\(handle)") {
                            Link(destination: url) { Label("Telegram", systemImage: "paperplane.fill") }
                                .buttonStyle(PrimaryButtonStyle())
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
    }
}

/// Catalog badge titles come from the server in Russian (as in the mod); custom badges keep their own title.
enum BadgeNames {
    static func title(_ t: String) -> String {
        switch t {
        case "Олд": return T("Олд")
        case "Менеджер": return T("Менеджер")
        case "Помощь в разработке": return T("Помощь в разработке")
        case "Фишка-дел": return T("Фишка-дел")
        case "Медийка": return T("Медийка")
        case "Друг": return T("Друг")
        case "Сладость": return T("Сладость")
        case "Жырный СкайТокер": return T("Жырный СкайТокер")
        default: return t
        }
    }
}
