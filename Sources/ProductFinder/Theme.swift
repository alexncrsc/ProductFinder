import SwiftUI

/// Visual language shared by all views: the app icon's blue → violet gradient, soft cards, rounded pills.
enum Theme {
    static let blue = Color(red: 0.20, green: 0.55, blue: 1.0)
    static let violet = Color(red: 0.40, green: 0.25, blue: 0.95)
    static let brand = LinearGradient(colors: [blue, violet], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let brandSoft = LinearGradient(colors: [blue.opacity(0.14), violet.opacity(0.14)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let good = Color(red: 0.16, green: 0.66, blue: 0.38)
    static let star = Color(red: 1.0, green: 0.68, blue: 0.10)
    static let corner: CGFloat = 14
}

/// A card surface that works in light and dark mode.
struct CardBackground: ViewModifier {
    var corner: CGFloat = Theme.corner
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
            )
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.07))
            )
            .shadow(color: .black.opacity(0.06), radius: 8, y: 3)
    }
}

extension View {
    func card(corner: CGFloat = Theme.corner) -> some View { modifier(CardBackground(corner: corner)) }
}

/// Primary call-to-action button in the brand gradient.
struct BrandButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.brand)
                    .opacity(isEnabled ? 1 : 0.4)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .brightness(configuration.isPressed ? -0.05 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Quiet secondary button: soft fill, rounded.
struct SoftButtonStyle: ButtonStyle {
    var padding: CGFloat = 8
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.14 : 0.07))
            )
            .contentShape(Rectangle())
    }
}

/// Placeholder block that gently pulses while content loads.
struct Shimmer: View {
    var corner: CGFloat = 8
    @State private var on = false
    var body: some View {
        RoundedRectangle(cornerRadius: corner, style: .continuous)
            .fill(Color.primary.opacity(on ? 0.10 : 0.05))
            .onAppear { withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { on = true } }
    }
}
