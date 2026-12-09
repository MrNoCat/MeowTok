// MeowPatcher — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
import SwiftUI

enum MeowPalette {
    static let bgTop = Color(red: 0.05, green: 0.07, blue: 0.12)
    static let bgBottom = Color(red: 0.03, green: 0.04, blue: 0.08)
    static let surface = Color(red: 0.09, green: 0.12, blue: 0.19).opacity(0.88)
    static let surfaceElevated = Color(red: 0.12, green: 0.16, blue: 0.25).opacity(0.92)
    static let border = Color.white.opacity(0.09)
    static let accent = Color(red: 0.45, green: 0.80, blue: 0.98)
    static let accentSecondary = Color(red: 0.65, green: 0.55, blue: 0.98)
    static let success = Color(red: 0.25, green: 0.85, blue: 0.58)
    static let warning = Color(red: 0.98, green: 0.76, blue: 0.30)
    static let danger = Color(red: 0.96, green: 0.34, blue: 0.38)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.66)

    static var bgGradient: LinearGradient {
        LinearGradient(colors: [bgTop, bgBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var accentGradient: LinearGradient {
        LinearGradient(colors: [accent, accentSecondary], startPoint: .leading, endPoint: .trailing)
    }
}

struct MeowCardModifier: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(MeowPalette.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(MeowPalette.border, lineWidth: 1)
                    )
            )
    }
}

extension View {
    func meowCard(padding: CGFloat = 16) -> some View {
        modifier(MeowCardModifier(padding: padding))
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
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(MeowPalette.accentGradient)
                    .opacity(disabled ? 0.38 : (configuration.isPressed ? 0.82 : 1.0))
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}
