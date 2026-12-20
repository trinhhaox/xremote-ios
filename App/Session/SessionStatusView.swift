import SwiftUI

/// Everything shown instead of the remote screen: progress, the code prompt, and reasons for stopping.
struct SessionStatusView: View {
    let session: RemoteSession
    let onClose: () -> Void
    @Environment(TailscaleControl.self) private var tailscale
    @State private var isSlow = false

    var body: some View {
        GeometryReader { area in
            ScrollView {
                VStack(spacing: 26) {
                    LinkScene(style: content.scene, platform: session.host.platform)
                    VStack(spacing: 8) {
                        Text(content.title).font(.title2.bold())
                        if let detail = content.detail { Text(detail).foregroundStyle(.secondary) }
                    }
                    .multilineTextAlignment(.center)
                    .accessibilityElement(children: .combine)
                    actions
                }
                .padding(24)
                .frame(maxWidth: 420)
                .frame(maxWidth: .infinity, minHeight: area.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(.black)
        .animation(.smooth(duration: 0.35), value: session.phase)
        .onChange(of: tailscale.state) { _, state in
            // Switched on while the failure is showing: try again without another tap.
            if state == .on, session.phase == .ended(.unreachable), session.host.address.mode == .tailscale { session.start() }
        }
        .task(id: session.phase) {
            isSlow = false
            guard isWorking else { return }
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { withAnimation { isSlow = true } }
        }
    }

    private var needsTailscale: Bool { session.host.address.mode == .tailscale && tailscale.state != .on }

    private var isWorking: Bool {
        switch session.phase {
        case .connecting, .reconnecting, .live, .suspended: true
        default: false
        }
    }

    @ViewBuilder private var actions: some View {
        VStack(spacing: 10) {
            switch session.phase {
            case .needsCode(let wasWrong):
                CodeEntry(wasWrong: wasWrong, onSubmit: session.submit)
            case .confirmsTakeover:
                Button("Đổi chiều điều khiển", action: session.takeOver).buttonStyle(.primary)
            case .ended(let reason) where reason != .sameDevice:
                if reason == .unreachable, needsTailscale {
                    Button(action: tailscale.toggle) {
                        Label(tailscale.state == .missing ? "Cài Tailscale" : "Bật Tailscale", systemImage: tailscale.state == .missing ? "arrow.down.circle" : "power")
                    }
                    .buttonStyle(.primary)
                    Button("Kết nối lại", action: session.start).buttonStyle(.secondary)
                } else {
                    Button { session.start() } label: { Label("Kết nối lại", systemImage: "arrow.clockwise") }.buttonStyle(.primary)
                }
                if reason == .unreachable, session.host.address.mode == .direct, let url = URL(string: UIApplication.openSettingsURLString) {
                    Link("Mở Cài đặt", destination: url).buttonStyle(.secondary)
                }
            default: EmptyView()
            }
            Button(isWorking ? "Huỷ" : "Đóng", action: onClose).buttonStyle(.secondary)
        }
    }

    private struct Content {
        let scene: LinkScene.Style
        let title: LocalizedStringKey
        var detail: LocalizedStringKey?
    }

    private var content: Content {
        switch session.phase {
        case .connecting, .live, .suspended:
            Content(scene: .flowing(.brand), title: "Đang kết nối tới \(session.host.name)", detail: isSlow ? "Lâu hơn bình thường. Kiểm tra máy tính có đang bật không." : nil)
        case .reconnecting:
            Content(scene: .flowing(.orange), title: "Đang nối lại…", detail: "Mạng vừa bị ngắt. Phiên sẽ tiếp tục khi có mạng.")
        case .needsCode:
            Content(scene: .stopped("lock.fill", .brand), title: "Nhập mã truy cập", detail: "Mã 6 ký tự hiện trong Xremote trên máy tính.")
        case .confirmsTakeover:
            Content(scene: .stopped("arrow.left.arrow.right", .orange), title: "Máy tính đang điều khiển thiết bị này", detail: "Nếu đổi chiều, phiên hiện tại của máy tính sẽ dừng.")
        case let .ended(reason): ended(reason)
        }
    }

    private func ended(_ reason: SessionEnd) -> Content {
        switch reason {
        case .replaced:
            Content(scene: .stopped("person.2.fill", .orange), title: "Thiết bị khác đã kết nối", detail: "Mỗi lúc chỉ một thiết bị xem được máy tính này.")
        case .directionSwitched:
            Content(scene: .stopped("arrow.left.arrow.right", .orange), title: "Máy tính đã đổi chiều điều khiển")
        case .sameDevice:
            Content(scene: .stopped("exclamationmark.triangle.fill", .orange), title: "Đây là chính thiết bị này")
        case .noDisplay:
            Content(scene: .stopped("display.trianglebadge.exclamationmark", .orange), title: "Máy tính không có màn hình nào", detail: "Mở nắp máy hoặc cắm màn hình, rồi thử lại.")
        case .screenRecordingOff:
            Content(scene: .stopped("eye.slash.fill", .orange), title: "Máy tính chưa cho phép ghi màn hình", detail: "Bật quyền Ghi màn hình cho Xremote trong Cài đặt hệ thống của máy tính.")
        case .unsupportedHost:
            Content(scene: .stopped("questionmark", .orange), title: "Địa chỉ này không phải máy chạy Xremote")
        case .unreachable where needsTailscale:
            Content(scene: .stopped("network.slash", .orange), title: tailscale.state == .missing ? "Chưa có Tailscale" : "Tailscale đang tắt", detail: "Máy tính này chỉ kết nối được qua Tailscale.")
        case .unreachable:
            Content(
                scene: .stopped("wifi.exclamationmark", .red), title: "Không kết nối được",
                detail: session.host.address.mode == .tailscale
                    ? "Kiểm tra máy tính đang bật, Xremote đang chạy và Tailscale đã bật trên cả hai thiết bị."
                    : "Kiểm tra hai thiết bị cùng mạng, và Xremote được phép dùng Mạng cục bộ trong Cài đặt của iPhone."
            )
        case let .tooManyAttempts(seconds):
            Content(scene: .stopped("hourglass", .orange), title: "Máy tính tạm từ chối", detail: "Thử lại sau \(seconds ?? 60) giây.")
        case let .rejected(text):
            Content(scene: .stopped("hand.raised.fill", .red), title: "Máy tính từ chối kết nối", detail: text.map { "\($0)" })
        }
    }
}
