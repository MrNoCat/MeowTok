// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import SwiftUI
import UIKit

/// MeowTok signature lavender-violet dark palette by m3owmeres.
enum Palette {
    static let accent = Color(hex: 0xA78BFA)
    static let sky = Color(hex: 0xD8B4FE)
    static let onSky = Color(hex: 0x1E1033)
    static let bg = Color(hex: 0x0A0812)
    static let surface = Color(hex: 0x141022)
    static let surface2 = Color(hex: 0x1E1833)
    static let text = Color(hex: 0xF5F2FA)
    static let muted = Color(hex: 0xA79BBF)
    static let danger = Color(hex: 0xF87171)
    static let success = Color(hex: 0x6EE7B7)
    static let warning = Color(hex: 0xFCD34D)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

enum Font2 {
    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
    static func selection() { UISelectionFeedbackGenerator().selectionChanged() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

/// The mod's scalloped «spark» chip outline (CLDShapes.m), as a SwiftUI shape.
struct Spark: Shape {
    var lobes = 9
    var depth: CGFloat = 0.07

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        var p = Path()
        let steps = 180
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
            let rr = r * (1 - depth + depth * cos(CGFloat(lobes) * t))
            let pt = CGPoint(x: c.x + rr * cos(t - .pi / 2), y: c.y + rr * sin(t - .pi / 2))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

struct Card: ViewModifier {
    var padding: CGFloat = 18
    var fill: Color = Palette.surface

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(fill)
                    .overlay(
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
                    )
            )
    }
}

extension View {
    func card(padding: CGFloat = 18, fill: Color = Palette.surface) -> some View {
        modifier(Card(padding: padding, fill: fill))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var enabled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Font2.rounded(17, .semibold))
            .foregroundColor(enabled ? Palette.onSky : Palette.muted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Capsule().fill(enabled ? Palette.sky : Palette.surface2))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var tint: Color = Palette.sky

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Font2.rounded(15, .semibold))
            .foregroundColor(tint)
            .padding(.vertical, 11)
            .padding(.horizontal, 16)
            .background(Capsule().fill(tint.opacity(0.12)))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct Pill: View {
    let text: String
    var icon: String? = nil
    var tint: Color = Palette.sky

    var body: some View {
        HStack(spacing: 5) {
            if let icon { Image(systemName: icon).font(.system(size: 11, weight: .bold)) }
            Text(text).font(Font2.rounded(12, .semibold))
        }
        .foregroundColor(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(tint.opacity(0.14)))
    }
}

/// Icon in a spark chip, like the rows of the mod's settings screen.
struct SparkIcon: View {
    let systemName: String
    var size: CGFloat = 38

    var body: some View {
        ZStack {
            Spark().fill(Palette.sky)
            Image(systemName: systemName)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundColor(Palette.onSky)
        }
        .frame(width: size, height: size)
    }
}

struct Backdrop: View {
    var body: some View {
        ZStack {
            Palette.bg
            RadialGradient(colors: [Palette.accent.opacity(0.28), .clear],
                           center: .init(x: 0.5, y: -0.05), startRadius: 10, endRadius: 420)
        }
        .ignoresSafeArea()
    }
}

struct SectionTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Font2.rounded(13, .semibold))
            .foregroundColor(Palette.muted)
            .textCase(.uppercase)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

enum Format {
    /// Decimal units like ByteCountFormatter's .file style, but in the app language, not the system one.
    static func bytes(_ n: Int64) -> String {
        let units = L10n.language == .en ? ["bytes", "KB", "MB", "GB"] : ["Б", "КБ", "МБ", "ГБ"]
        var v = Double(n)
        var i = 0
        while v >= 1000, i < units.count - 1 { v /= 1000; i += 1 }
        let f = NumberFormatter()
        f.locale = L10n.language.locale
        f.maximumFractionDigits = i < 2 ? 0 : 1
        return "\(f.string(from: NSNumber(value: v)) ?? String(Int(v))) \(units[i])"
    }

    static func date(_ d: Date?) -> String {
        guard let d else { return "—" }
        let f = DateFormatter()
        f.locale = L10n.language.locale
        f.dateStyle = .medium
        f.timeStyle = .none
        return f.string(from: d)
    }

    /// 1.3.0: an average rating, «4,5» / «4.5» by the patcher's language.
    static func rating(_ v: Double) -> String {
        let f = NumberFormatter()
        f.locale = L10n.language.locale
        f.minimumFractionDigits = 1
        f.maximumFractionDigits = 1
        return f.string(from: NSNumber(value: v)) ?? String(format: "%.1f", v)
    }

    /// 1.2.5: date and time of a scheduled release, in the patcher's language.
    static func dateTime(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = L10n.language.locale
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: d)
    }
}

enum Brand {
    /// The logo ships as loose Logo@2x/@3x.png (no asset catalog: actool doesn't run on Linux).
    /// SwiftUI's Image("Logo") only searches asset catalogs and rendered nothing; UIImage(named:) finds loose files.
    static var logo: Image { Image(uiImage: UIImage(named: "Logo") ?? UIImage()) }
}
