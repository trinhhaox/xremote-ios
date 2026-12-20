import SwiftUI
import UIKit

extension Color {
    static let brand = Color("Brand")
    /// Readable on the brand colour, which is dark in light mode and bright in dark mode.
    /// Indigo is dark enough in both appearances to carry white text.
    static let onBrand = Color.white
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
}

/// The main action of a screen.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(isEnabled ? Color.onBrand : .secondary)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 16)
            .background(isEnabled ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.quaternary), in: .rect(cornerRadius: 15))
            .pressEffect(configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(configuration.role == .destructive ? Color.red : .primary)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 16)
            .background(Color.primary.opacity(0.09), in: .rect(cornerRadius: 15))
            .pressEffect(configuration.isPressed)
    }
}

/// For whole cards that act as one button.
struct CardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(.rect(cornerRadius: 22)).pressEffect(configuration.isPressed)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle { static var primary: PrimaryButtonStyle { .init() } }
extension ButtonStyle where Self == SecondaryButtonStyle { static var secondary: SecondaryButtonStyle { .init() } }
extension ButtonStyle where Self == CardButtonStyle { static var card: CardButtonStyle { .init() } }

private struct PressEffect: ViewModifier {
    let isPressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 1), value: isPressed)
    }
}

extension View {
    func pressEffect(_ isPressed: Bool) -> some View { modifier(PressEffect(isPressed: isPressed)) }

    func cardStyle() -> some View {
        padding(18).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: 22))
    }
}

/// A settings row title with its symbol on a small tile.
struct IconLabel: View {
    let title: LocalizedStringKey
    let symbol: String

    init(_ title: LocalizedStringKey, _ symbol: String) {
        self.title = title
        self.symbol = symbol
    }

    var body: some View {
        Label {
            Text(title).foregroundStyle(Color.primary)
        } icon: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.brand)
                .frame(width: 30, height: 30)
                .background(Color.brand.opacity(0.15), in: .rect(cornerRadius: 8))
        }
    }
}
