import RemoteCore
import SwiftUI

enum PanelAction { case paste, files, photos, transfers, guide, disconnect }

/// Every session control, each with its name, growing out of the control bar.
struct ControlPanel: View {
    let session: RemoteSession
    @Binding var mode: PointerMode
    @Binding var showsMouse: Bool
    @Binding var showsStatistics: Bool
    let perform: (PanelAction) -> Void
    let onClose: () -> Void

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .frame(maxWidth: 380)
        .background(.regularMaterial, in: .rect(cornerRadius: 28))
        .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(.white.opacity(0.12)) }
        .clipShape(.rect(cornerRadius: 28))
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
    }

    private var content: some View {
        VStack(spacing: 14) {
            header
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 4), spacing: 12) {
                tile("Dán sang máy", "doc.on.clipboard") { perform(.paste) }
                tile("Gửi tệp", "folder") { perform(.files) }
                tile("Gửi ảnh", "photo") { perform(.photos) }
                tile("Đã chuyển", "tray.full") { perform(.transfers) }
                tile("Chuột ảo", "computermouse", isOn: showsMouse) { showsMouse.toggle() }
                tile("Âm thanh", session.isSoundOn ? "speaker.wave.2" : "speaker.slash", isOn: session.isSoundOn, session.toggleSound)
                tile("Thông số", "waveform.path.ecg", isOn: showsStatistics) { showsStatistics.toggle() }
                tile("Cử chỉ", "hand.draw") { perform(.guide) }
            }
            PointerModePicker(mode: $mode)
            if let displays = session.status?.displays, displays.count > 1 { displayPicker(displays) }
            Button(role: .destructive) { perform(.disconnect) } label: {
                Label("Ngắt kết nối", systemImage: "xmark.circle.fill")
            }
            .buttonStyle(.secondary)
        }
        .padding(16)
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: session.host.name).font(.headline).lineLimit(1)
                quality.font(.caption)
            }
            Spacer()
            Button("Thu gọn", systemImage: "xmark", action: onClose)
                .labelStyle(.iconOnly).font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                .frame(width: 32, height: 32).background(.quaternary, in: .circle)
                .frame(width: 44, height: 44).contentShape(.rect)
        }
        .padding(.leading, 4)
    }

    @ViewBuilder private var quality: some View {
        if let delay = session.statistics.roundTripMilliseconds {
            let (text, color): (LocalizedStringKey, Color) = delay < 80 ? ("Kết nối tốt", .brand) : delay < 200 ? ("Kết nối trung bình", .yellow) : ("Kết nối chậm", .orange)
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(text) + Text(verbatim: " · \(delay) ms")
            }
            .foregroundStyle(.secondary).monospacedDigit()
        } else {
            Text("Đang đo…").foregroundStyle(.secondary)
        }
    }

    private func tile(_ title: LocalizedStringKey, _ symbol: String, isOn: Bool? = nil, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .medium))
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: isOn)
                    .foregroundStyle(isOn == true ? Color.black : .white)
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .background(isOn == true ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.white.opacity(0.12)), in: .rect(cornerRadius: 16))
                Text(title).font(.caption).foregroundStyle(.white).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.card)
        .accessibilityAddTraits(isOn == true ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isOn)
    }

    private func displayPicker(_ displays: [HostDisplay]) -> some View {
        HStack {
            Label("Màn hình", systemImage: "display.2").font(.subheadline)
            Spacer()
            Picker("Màn hình", selection: Binding { session.displayID } set: { id in displays.first { $0.id == id }.map(session.show) }) {
                ForEach(displays) { Text(verbatim: $0.name).tag(Optional($0.id)) }
            }
            .labelsHidden()
        }
        .padding(.horizontal, 4)
    }
}
