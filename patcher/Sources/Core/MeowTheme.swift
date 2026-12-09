// MeowPatcher — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
import SwiftUI
import UIKit

enum MeowAccentPreset: String, CaseIterable, Identifiable {
    case ice, mint, lavender, gold
    var id: String { rawValue }

    var primary: Color {
        switch self {
        case .ice:      return Color(red: 0.48, green: 0.82, blue: 0.99)
        case .mint:     return Color(red: 0.42, green: 0.90, blue: 0.68)
        case .lavender: return Color(red: 0.72, green: 0.60, blue: 0.99)
        case .gold:     return Color(red: 0.98, green: 0.80, blue: 0.42)
        }
    }

    var secondary: Color {
        switch self {
        case .ice:      return Color(red: 0.56, green: 0.56, blue: 0.98)
        case .mint:     return Color(red: 0.30, green: 0.74, blue: 0.88)
        case .lavender: return Color(red: 0.95, green: 0.54, blue: 0.82)
        case .gold:     return Color(red: 0.96, green: 0.54, blue: 0.34)
        }
    }
}

final class MeowThemeStore: ObservableObject {
    static let shared = MeowThemeStore()

    @Published var preset: MeowAccentPreset {
        didSet { UserDefaults.standard.set(preset.rawValue, forKey: "meowpatcher.accent") }
    }

    private init() {
        if let raw = UserDefaults.standard.string(forKey: "meowpatcher.accent"),
           let p = MeowAccentPreset(rawValue: raw) {
            self.preset = p
        } else {
            self.preset = .mint
        }
    }
}

enum MeowPalette {
    static let bg = Color(red: 0.045, green: 0.055, blue: 0.085)
    static let bgDeep = Color(red: 0.025, green: 0.030, blue: 0.050)
    static let surface = Color(red: 0.085, green: 0.105, blue: 0.155).opacity(0.92)
    static let surfaceSoft = Color(red: 0.11, green: 0.135, blue: 0.195).opacity(0.75)
    static let hairline = Color.white.opacity(0.085)
    static let hairlineBright = Color.white.opacity(0.16)
    static let success = Color(red: 0.27, green: 0.86, blue: 0.58)
    static let warning = Color(red: 0.98, green: 0.76, blue: 0.30)
    static let danger = Color(red: 0.96, green: 0.34, blue: 0.38)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.64)
    static let textTertiary = Color.white.opacity(0.42)

    static var accent: Color { MeowThemeStore.shared.preset.primary }
    static var accentSecondary: Color { MeowThemeStore.shared.preset.secondary }

    static var accentGradient: LinearGradient {
        LinearGradient(colors: [accent, accentSecondary], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var heroGlow: RadialGradient {
        RadialGradient(
            colors: [accent.opacity(0.22), accentSecondary.opacity(0.08), Color.clear],
            center: .top,
            startRadius: 10,
            endRadius: 340
        )
    }
}

struct MeowAmbientBackground: View {
    @ObservedObject private var theme = MeowThemeStore.shared
    var body: some View {
        ZStack {
            LinearGradient(colors: [MeowPalette.bg, MeowPalette.bgDeep], startPoint: .top, endPoint: .bottom)
            MeowPalette.heroGlow
                .offset(y: -40)
        }
        .ignoresSafeArea()
    }
}

struct MeowCardModifier: ViewModifier {
    var padding: CGFloat = 16
    var radius: CGFloat = 24
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(MeowPalette.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .stroke(MeowPalette.hairline, lineWidth: 1)
                    )
            )
    }
}

extension View {
    func meowCard(padding: CGFloat = 16, radius: CGFloat = 24) -> some View {
        modifier(MeowCardModifier(padding: padding, radius: radius))
    }
}

struct MeowPrimaryButtonStyle: ButtonStyle {
    var disabled: Bool = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .bold, design: .rounded))
            .foregroundColor(Color(red: 0.04, green: 0.06, blue: 0.10))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(MeowPalette.accentGradient)
                    .shadow(color: MeowPalette.accent.opacity(disabled ? 0 : 0.28), radius: 14, y: 6)
                    .opacity(disabled ? 0.34 : (configuration.isPressed ? 0.84 : 1.0))
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct MeowPillBadge: View {
    let text: String
    var color: Color = MeowPalette.accent
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let icon = icon {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
            }
            Text(text)
                .font(.system(size: 12, weight: .bold, design: .rounded))
        }
        .foregroundColor(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(color.opacity(0.15))
                .overlay(Capsule().stroke(color.opacity(0.28), lineWidth: 0.8))
        )
    }
}

struct MeowAppArtwork: View {
    let size: CGFloat
    var cornerRadius: CGFloat = 18

    var body: some View {
        if let img = UIImage(named: "Logo") ?? UIImage(named: "PatcherIcon") {
            Image(uiImage: img)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(MeowPalette.hairlineBright, lineWidth: 1)
                )
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(MeowPalette.accentGradient)
                    .frame(width: size, height: size)
                Image(systemName: "wand.and.stars")
                    .font(.system(size: size * 0.44, weight: .bold))
                    .foregroundColor(Color(red: 0.04, green: 0.06, blue: 0.10))
            }
        }
    }
}
