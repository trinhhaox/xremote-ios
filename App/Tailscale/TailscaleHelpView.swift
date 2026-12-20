import SwiftUI

/// Switch Tailscale in its own app now, or make the one-tap shortcut.
struct TailscaleHelpView: View {
    @Environment(TailscaleControl.self) private var tailscale
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    switchCard
                    shortcutCard
                }
                .frame(maxWidth: 520).frame(maxWidth: .infinity).padding()
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Tailscale")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } } }
        }
        .animation(.smooth, value: tailscale.state)
    }

    private var isOn: Bool { tailscale.state == .on }

    private var switchCard: some View {
        VStack(spacing: 16) {
            LinkScene(style: isOn ? .flowing(.brand) : .stopped("power", .orange), platform: "macos")
            VStack(spacing: 4) {
                Text(isOn ? "Tailscale đang bật" : "Tailscale đang tắt").font(.title3.weight(.semibold))
                Text("iOS chỉ cho bật tắt trong ứng dụng Tailscale. Gạt công tắc ở đó rồi quay lại đây.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            Button(action: tailscale.openApp) { Label("Mở Tailscale", systemImage: "arrow.up.forward.app") }.buttonStyle(.primary)
        }
        .cardStyle()
    }

    private var shortcutCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Bật tắt ngay trong Xremote").font(.headline)
                Text("Tạo một phím tắt, chỉ làm một lần.").font(.subheadline).foregroundStyle(.secondary)
            }
            step(1, "Bấm Tạo phím tắt bên dưới.")
            step(2, "Tìm Tailscale, chọn tác vụ Toggle.")
            step(3, "Đặt tên đúng như dưới đây, rồi bấm Xong.")
            Button { UIPasteboard.general.string = TailscaleControl.shortcutName } label: {
                HStack {
                    Text(verbatim: TailscaleControl.shortcutName).font(.body.monospaced())
                    Spacer()
                    Label("Sao chép tên", systemImage: "doc.on.doc").labelStyle(.iconOnly).foregroundStyle(Color.brand)
                }
                .padding(.horizontal, 14).frame(minHeight: 48)
                .background(Color(uiColor: .tertiarySystemGroupedBackground), in: .rect(cornerRadius: 12))
            }
            .buttonStyle(.card)
            if tailscale.shortcutFailed {
                Label("Chưa chạy được phím tắt. Kiểm tra lại tên và tác vụ.", systemImage: "exclamationmark.circle.fill")
                    .font(.subheadline).foregroundStyle(.red)
            }
            VStack(spacing: 10) {
                Button("Tạo phím tắt", action: tailscale.makeShortcut).buttonStyle(.secondary)
                Button("Đã tạo xong, chạy thử", action: tailscale.runShortcut).buttonStyle(.secondary)
            }
        }
        .cardStyle()
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(verbatim: "\(number)").font(.subheadline.weight(.bold)).foregroundStyle(Color.brand)
                .frame(width: 26, height: 26).background(Color.brand.opacity(0.15), in: .circle)
            Text(text).font(.subheadline)
        }
        .accessibilityElement(children: .combine)
    }
}
