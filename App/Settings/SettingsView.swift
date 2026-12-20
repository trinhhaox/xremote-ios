import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(TailscaleControl.self) private var tailscale
    @AppStorage(SettingKey.fps) private var fps = 60
    @AppStorage(SettingKey.quality) private var quality = QualityChoice.automatic
    @AppStorage(SettingKey.codec) private var codec = CodecChoice.automatic
    @AppStorage(SettingKey.sound) private var isSoundOn = true
    @AppStorage(SettingKey.copiesClipboard) private var copiesClipboard = true
    @AppStorage(SettingKey.pointerMode) private var mode = PointerMode.trackpad
    @AppStorage(SettingKey.showsMouse) private var showsMouse = true
    @AppStorage(SettingKey.pointerSpeed) private var speed = 1.4
    @AppStorage(SettingKey.language) private var language = AppLanguageChoice.system

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PointerModePicker(mode: $mode).listRowSeparator(.hidden)
                    if mode == .trackpad { speedRow }
                    Toggle(isOn: $showsMouse) { IconLabel("Chuột ảo", "computermouse.fill") }
                    NavigationLink { GestureGuideView(isPushed: true) } label: { IconLabel("Cử chỉ điều khiển", "hand.draw.fill") }
                } header: {
                    Text("Điều khiển")
                }
                Section {
                    Button(action: openTailscale) { IconLabel(tailscale.state == .missing ? "Cài Tailscale" : "Bật tắt Tailscale", "network") }
                } header: {
                    Text("Kết nối")
                }
                Section {
                    Picker(selection: $quality) {
                        Text("Tự động").tag(QualityChoice.automatic)
                        Text("Cao").tag(QualityChoice.high)
                        Text("Tiết kiệm dữ liệu").tag(QualityChoice.dataSaver)
                    } label: { IconLabel("Chất lượng", "sparkles.tv.fill") }
                    Picker(selection: $fps) {
                        ForEach([30, 60, 120], id: \.self) { Text(verbatim: "\($0)").tag($0) }
                    } label: { IconLabel("Khung hình mỗi giây", "film.fill") }
                    Picker(selection: $codec) {
                        Text("Tự động").tag(CodecChoice.automatic)
                        Text(verbatim: "H.264").tag(CodecChoice.h264)
                        Text(verbatim: "H.265").tag(CodecChoice.h265)
                    } label: { IconLabel("Chuẩn nén", "cpu.fill") }
                    Toggle(isOn: $isSoundOn) { IconLabel("Âm thanh của máy tính", "speaker.wave.2.fill") }
                } header: {
                    Text("Hình ảnh và âm thanh")
                } footer: {
                    Text("Thay đổi có hiệu lực từ lần kết nối sau.")
                }
                Section {
                    Toggle(isOn: $copiesClipboard) { IconLabel("Nhận chữ sao chép trên máy tính", "doc.on.clipboard.fill") }
                } header: {
                    Text("Bộ nhớ tạm")
                } footer: {
                    Text("Chữ bạn sao chép trên máy tính trong lúc kết nối sẽ dán được trên thiết bị này. Chiều ngược lại dùng nút Dán sang máy.")
                }
                Section {
                    Picker(selection: $language) {
                        Text("Theo hệ thống").tag(AppLanguageChoice.system)
                        Text(verbatim: "Tiếng Việt").tag(AppLanguageChoice.vi)
                        Text(verbatim: "English").tag(AppLanguageChoice.en)
                    } label: { IconLabel("Ngôn ngữ", "globe") }
                } header: {
                    Text("Ngôn ngữ")
                }
                Section {
                    Link(destination: URL(string: "https://zalo.me/3972600953931944918")!) { IconLabel("Hỗ trợ qua Zalo", "bubble.left.and.bubble.right.fill") }
                    NavigationLink { LicensesView() } label: { IconLabel("Giấy phép mã nguồn mở", "doc.text.fill") }
                    LabeledContent { Text(verbatim: Bundle.main.versionText) } label: { IconLabel("Phiên bản", "info.circle.fill") }
                }
            }
            .navigationTitle("Cài đặt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } } }
        }
        .sheet(isPresented: Bindable(tailscale).isShowingHelp) { TailscaleHelpView() }
        .presentationDragIndicator(.visible)
    }

    private func openTailscale() {
        if tailscale.state == .missing { tailscale.install() } else { tailscale.isShowingHelp = true }
    }

    private var speedRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            IconLabel("Tốc độ con trỏ", "cursorarrow.motionlines")
            Slider(value: $speed, in: 0.6...3) { Text("Tốc độ con trỏ") } minimumValueLabel: {
                Image(systemName: "tortoise.fill").foregroundStyle(.secondary)
            } maximumValueLabel: {
                Image(systemName: "hare.fill").foregroundStyle(.secondary)
            }
        }
    }
}

private struct LicensesView: View {
    private let text = Bundle.main.url(forResource: "WebRTC-LICENSE", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""

    var body: some View {
        ScrollView { Text(verbatim: text).font(.caption.monospaced()).padding() }
            .navigationTitle("Giấy phép mã nguồn mở")
            .navigationBarTitleDisplayMode(.inline)
    }
}

private extension Bundle {
    var versionText: String {
        let version = object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let build = object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return "\(version) (\(build))"
    }
}
