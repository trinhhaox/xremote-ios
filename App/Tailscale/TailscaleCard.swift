import SwiftUI

/// Tailscale's state with its switch, or the way to install it.
struct TailscaleCard: View {
    @Environment(TailscaleControl.self) private var tailscale
    @State private var taps = 0

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold)).foregroundStyle(color)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 42, height: 42).background(color.opacity(0.15), in: .rect(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            control
        }
        .padding(14)
        .background(Color.card, in: .rect(cornerRadius: 22))
        .animation(.smooth(duration: 0.3), value: tailscale.state)
        .sensoryFeedback(.success, trigger: tailscale.state) { $1 == .on && $0 != .on }
    }

    @ViewBuilder private var control: some View {
        if tailscale.state == .missing {
            Button("Cài Tailscale", action: tailscale.install).buttonStyle(.borderedProminent).buttonBorderShape(.capsule).foregroundStyle(Color.onBrand)
        } else {
            // The switch shows the real state, which only changes when Tailscale itself does.
            Toggle("Tailscale", isOn: Binding { tailscale.state == .on } set: { _ in
                taps += 1
                tailscale.toggle()
            })
            .labelsHidden()
            .id(taps)
        }
    }

    private var symbol: String {
        switch tailscale.state {
        case .missing: "arrow.down.circle.fill"
        case .off: "network.slash"
        case .on: "network"
        }
    }

    private var color: Color { tailscale.state == .off ? .orange : .brand }

    private var title: LocalizedStringKey {
        switch tailscale.state {
        case .missing: "Chưa có Tailscale"
        case .off: "Tailscale đang tắt"
        case .on: "Tailscale đang bật"
        }
    }

    private var detail: LocalizedStringKey {
        switch tailscale.state {
        case .missing: "Cần có để kết nối khi khác mạng. Miễn phí cho cá nhân."
        case .off: "Bật để kết nối khi khác mạng."
        case .on: "Kết nối được từ mọi nơi."
        }
    }
}
