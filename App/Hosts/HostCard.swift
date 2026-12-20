import RemoteCore
import SwiftUI

enum HostAction { case connect, turnOnTailscale, wake, rename, remove }

/// One computer: its state at a glance and the one action that makes sense now.
struct HostCard: View {
    let host: SavedHost
    let presence: HostMonitor.Presence
    /// The computer is only reachable through Tailscale, which is off or not installed.
    let needsTailscale: Bool
    let perform: (HostAction) -> Void
    @Environment(TailscaleControl.self) private var tailscale
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                if !typeSize.isAccessibilitySize {
                    ComputerScene(platform: host.platform, isOn: presence == .ready).frame(width: 84, height: 62)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text(host.name).font(.title3.weight(.semibold)).lineLimit(2)
                    PresenceLabel(presence: presence)
                    details.font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                menu
            }
            mainButton
        }
        .cardStyle()
        .contextMenu { actions }
        .animation(.smooth(duration: 0.3), value: presence)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label {
                Text(host.address.mode == .tailscale ? "Tailscale" : "Mạng nội bộ")
            } icon: {
                Image(systemName: host.address.mode == .tailscale ? "network" : "wifi")
            }
            if let date = host.lastConnected {
                Label { Text("Dùng \(date.formatted(.relative(presentation: .named).locale(locale)))") } icon: { Image(systemName: "clock") }
            }
        }
        .labelStyle(DetailLabelStyle())
    }

    @ViewBuilder private var mainButton: some View {
        switch presence {
        case .missing where needsTailscale:
            Button { perform(.turnOnTailscale) } label: {
                Label(tailscale.state == .missing ? "Cài Tailscale" : "Bật Tailscale", systemImage: tailscale.state == .missing ? "arrow.down.circle" : "power")
            }
            .buttonStyle(.primary)
        case .ready:
            Button { perform(.connect) } label: { Label("Kết nối", systemImage: "cursorarrow.rays") }.buttonStyle(.primary)
        case .checking:
            Button { perform(.connect) } label: { Text("Kết nối") }.buttonStyle(.secondary)
        case .missing:
            HStack(spacing: 10) {
                if canWake {
                    Button { perform(.wake) } label: { Label("Đánh thức", systemImage: "power") }.buttonStyle(.secondary)
                }
                Button { perform(.connect) } label: { Label("Thử lại", systemImage: "arrow.clockwise") }.buttonStyle(.secondary)
            }
        }
    }

    private var canWake: Bool { presence == .missing && host.lan?.isEmpty == false }

    private var menu: some View {
        Menu { actions } label: {
            Label("Tuỳ chọn máy", systemImage: "ellipsis").labelStyle(.iconOnly)
                .font(.body.weight(.semibold)).foregroundStyle(Color.secondary)
                .frame(width: 44, height: 44).contentShape(.rect)
        }
        .padding(.top, -10).padding(.trailing, -12)
    }

    @ViewBuilder private var actions: some View {
        Section(host.address.host) {
            Button("Đổi tên", systemImage: "pencil") { perform(.rename) }
            if canWake { Button("Đánh thức", systemImage: "power") { perform(.wake) } }
            Button("Xoá", systemImage: "trash", role: .destructive) { perform(.remove) }
        }
    }
}

private struct DetailLabelStyle: LabelStyle {
    @ScaledMetric(relativeTo: .footnote) private var iconWidth = 16

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.imageScale(.small).frame(width: iconWidth)
            configuration.title
        }
    }
}

private struct PresenceLabel: View {
    let presence: HostMonitor.Presence
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenesPaused) private var isPaused
    @ScaledMetric(relativeTo: .subheadline) private var iconWidth = 16

    var body: some View {
        HStack(spacing: 7) {
            dot.frame(width: iconWidth, height: iconWidth)
            Text(text).font(.subheadline.weight(.medium))
        }
        .foregroundStyle(presence == .ready ? Color.brand : .secondary)
        .accessibilityElement(children: .combine)
    }

    private var text: LocalizedStringKey {
        switch presence {
        case .checking: "Đang kiểm tra…"
        case .ready: "Sẵn sàng"
        case .missing: "Không thấy máy"
        }
    }

    @ViewBuilder private var dot: some View {
        switch presence {
        case .checking: ProgressView().controlSize(.mini)
        case .missing: Image(systemName: "moon.zzz.fill").font(.caption)
        case .ready:
            Circle().frame(width: 9, height: 9).background {
                if !reduceMotion, !isPaused {
                    Circle().phaseAnimator([false, true]) { circle, isWide in
                        circle.scaleEffect(isWide ? 2.4 : 1).opacity(isWide ? 0 : 0.5)
                    } animation: { $0 ? .easeOut(duration: 1.6) : .linear(duration: 0.01) }
                }
            }
        }
    }
}
