import SwiftUI

/// Every gesture of the chosen control mode, each with a moving picture.
struct GestureGuideView: View {
    /// Opened from Settings, which already has a navigation bar and a Done button.
    var isPushed = false
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingKey.pointerMode) private var mode = PointerMode.trackpad
    @AppStorage(SettingKey.showsMouse) private var showsMouse = true

    var body: some View {
        if isPushed {
            guide
        } else {
            NavigationStack {
                guide.toolbar { ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } } }
            }
        }
    }

    private var guide: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PointerModePicker(mode: $mode)
                Text(mode == .trackpad ? "Màn hình là bàn di chuột: con trỏ đi theo ngón tay, không nhảy tới chỗ chạm." : "Chạm vào đâu, máy tính bấm đúng chỗ đó.")
                    .font(.subheadline).foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 14)], spacing: 14) {
                    ForEach(ScreenGesture.available(in: mode, showsMouse: showsMouse)) { card($0) }
                }
            }
            .padding()
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Cử chỉ điều khiển")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func card(_ gesture: ScreenGesture) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            GestureScene(gesture: gesture).frame(height: 150)
            VStack(alignment: .leading, spacing: 3) {
                Text(gesture.title).font(.headline)
                Text(gesture.detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4)
        }
        .padding(12)
        .background(Color.card, in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }
}

struct PointerModePicker: View {
    @Binding var mode: PointerMode

    var body: some View {
        Picker("Cách điều khiển", selection: $mode) {
            Text("Bàn di chuột").tag(PointerMode.trackpad)
            Text("Chạm trực tiếp").tag(PointerMode.touch)
        }
        .pickerStyle(.segmented)
    }
}
