import SwiftUI

/// The two buttons that stay on the remote screen; everything else is in the panel.
struct ControlBar: View {
    let onKeyboard: () -> Void
    let onMore: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            button("Bàn phím", "keyboard", onKeyboard)
            button("Điều khiển khác", "square.grid.2x2", onMore)
        }
        .padding(4)
        .background(.ultraThinMaterial, in: .capsule)
    }

    private func button(_ title: LocalizedStringKey, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).labelStyle(.iconOnly).font(.title3).foregroundStyle(.white)
                .frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.card)
    }
}
