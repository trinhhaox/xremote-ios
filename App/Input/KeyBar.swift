import RemoteCore
import SwiftUI

/// Keys the iOS keyboard lacks. Modifiers stay on until the next key.
struct KeyBar: View {
    let composer: TextComposer
    let platform: String

    private var isMac: Bool { platform == "macos" }

    var body: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    key("esc", "Escape")
                    key("tab", "Tab")
                    modifier(isMac ? "⌃" : "Ctrl", .control, label: "Control")
                    modifier(isMac ? "⌥" : "Alt", .option, label: isMac ? "Option" : "Alt")
                    modifier("⇧", .shift, label: "Shift")
                    modifier(isMac ? "⌘" : "Win", .command, label: isMac ? "Command" : "Windows")
                    key("←", "ArrowLeft", label: "Mũi tên trái")
                    key("↑", "ArrowUp", label: "Mũi tên lên")
                    key("↓", "ArrowDown", label: "Mũi tên xuống")
                    key("→", "ArrowRight", label: "Mũi tên phải")
                    key("⌦", "Delete", label: "Xoá phía sau")
                    moreKeys
                }
                .padding(.horizontal, 8)
            }
            Button(action: composer.hide) {
                Label("Ẩn bàn phím", systemImage: "keyboard.chevron.compact.down").labelStyle(.iconOnly).frame(width: 48, height: 44)
            }
        }
        .padding(.vertical, 4)
        .background(.bar)
    }

    private var moreKeys: some View {
        Menu("Fn") {
            ForEach(["Home", "End", "PageUp", "PageDown"], id: \.self) { code in Button(code) { composer.tap(code) } }
            Divider()
            ForEach(1...12, id: \.self) { number in Button("F\(number)") { composer.tap("F\(number)") } }
        }
        .keyStyle(isOn: false)
    }

    private func key(_ title: String, _ code: String, label: LocalizedStringKey? = nil) -> some View {
        Button(title) { composer.tap(code) }
            .buttonRepeatBehavior(.enabled)
            .keyStyle(isOn: false)
            .accessibilityLabel(label.map { Text($0) } ?? Text(verbatim: title))
    }

    private func modifier(_ title: String, _ modifier: KeyModifiers, label: String) -> some View {
        let isOn = composer.sticky.contains(modifier)
        return Button(title) { composer.toggle(modifier) }
            .keyStyle(isOn: isOn)
            .accessibilityLabel(Text(verbatim: label))
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private extension View {
    func keyStyle(isOn: Bool) -> some View {
        font(.body.weight(.medium))
            .foregroundStyle(isOn ? Color.black : .primary)
            .frame(minWidth: 44, minHeight: 40)
            .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary), in: .rect(cornerRadius: 9))
    }
}
