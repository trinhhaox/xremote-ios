import RemoteCore
import SwiftUI

struct HostListView: View {
    private enum Sheet: Identifiable {
        case add(scans: Bool), settings, guide
        var id: String { "\(self)" }
    }

    @Environment(HostStore.self) private var store
    @Environment(TailscaleControl.self) private var tailscale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var monitor = HostMonitor()
    @State private var sheet: Sheet?
    @State private var opened: SavedHost?
    @State private var wakeMessage: LocalizedStringKey?
    @State private var waitingForConsent: SavedHost?
    @State private var renamed: SavedHost?
    @State private var removed: SavedHost?
    @State private var newName = ""
    @AppStorage(SettingKey.acceptedPlainNetwork) private var acceptedPlainNetwork = false

    var body: some View {
        NavigationStack {
            ScrollView {
                Group {
                    if store.hosts.isEmpty {
                        VStack(spacing: 14) {
                            WelcomeView { sheet = .add(scans: true) } onType: { sheet = .add(scans: false) }
                            TailscaleCard()
                        }
                    } else {
                        computers
                    }
                }
                .padding()
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .refreshable { await monitor.check(store) }
            .navigationTitle(store.hosts.isEmpty ? "" : "Máy tính")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Cài đặt", systemImage: "gearshape") { sheet = .settings }
                }
            }
            .safeAreaInset(edge: .bottom) { if !store.hosts.isEmpty { addButton } }
        }
        .environment(\.scenesPaused, opened != nil || sheet != nil)
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case let .add(scans):
                AddHostView(startsScanning: scans) { link in
                    self.sheet = nil
                    open(store.add(link))
                }
            case .settings: SettingsView()
            case .guide: GestureGuideView()
            }
        }
        .sheet(isPresented: isShowingTailscaleHelp) { TailscaleHelpView() }
        .onChange(of: scenePhase) { if scenePhase == .active { tailscale.refresh() } }
        .fullScreenCover(item: $opened) { SessionView(host: $0, store: store) }
        .modifier(HostAlerts(
            waitingForConsent: $waitingForConsent, wakeMessage: $wakeMessage, renamed: $renamed, removed: $removed, newName: $newName,
            onConsent: { acceptedPlainNetwork = true; opened = $0 }, onRename: rename, onRemove: { host in withAnimation { store.remove(host) } }
        ))
        .task(id: "\(scenePhase == .active && opened == nil)-\(store.hosts.count)-\(tailscale.state)") {
            guard scenePhase == .active, opened == nil else { return }
            await monitor.watch(store)
        }
        .onAppear(perform: openFromLaunchArguments)
    }

    /// Settings and the session show the help themselves while they cover this screen.
    private var isShowingTailscaleHelp: Binding<Bool> {
        Binding { tailscale.isShowingHelp && sheet == nil && opened == nil } set: { tailscale.isShowingHelp = $0 }
    }

    private var usesTailscale: Bool { store.hosts.contains { $0.address.mode == .tailscale } }
    private func needsTailscale(_ host: SavedHost) -> Bool { host.address.mode == .tailscale && tailscale.state != .on }

    /// The computer used last comes first.
    private var sortedHosts: [SavedHost] {
        store.hosts.sorted { ($0.lastConnected ?? .distantPast) > ($1.lastConnected ?? .distantPast) }
    }

    private var computers: some View {
        VStack(spacing: 14) {
            if usesTailscale { TailscaleCard() }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 14, alignment: .top)], spacing: 14) {
                ForEach(sortedHosts) { host in
                    HostCard(host: host, presence: monitor.presence(of: host), needsTailscale: needsTailscale(host)) { perform($0, on: host) }
                }
            }
            Button { sheet = .guide } label: { guideCard }.buttonStyle(.card)
        }
    }

    private var guideCard: some View {
        HStack(spacing: 14) {
            if !typeSize.isAccessibilitySize { GestureScene(gesture: .zoom).frame(width: 104, height: 72) }
            VStack(alignment: .leading, spacing: 3) {
                Text("Cử chỉ điều khiển").font(.headline).foregroundStyle(Color.primary)
                Text("Di chuyển, bấm, kéo thả, phóng to").font(.subheadline).foregroundStyle(Color.secondary)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.secondary)
        }
        .padding(14).background(Color.card, in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }

    private var addButton: some View {
        Button { sheet = .add(scans: false) } label: {
            Label("Thêm máy", systemImage: "plus").font(.body.weight(.semibold)).foregroundStyle(Color.brand)
                .padding(.horizontal, 24).frame(minHeight: 50).background(.regularMaterial, in: .capsule)
                .overlay { Capsule().strokeBorder(Color.primary.opacity(0.1)) }
        }
        .buttonStyle(.card)
        .padding(.bottom, 8)
    }

    private func perform(_ action: HostAction, on host: SavedHost) {
        switch action {
        case .connect: open(host)
        case .turnOnTailscale: tailscale.toggle()
        case .wake: Task { wakeMessage = await monitor.wake(host, store: store) }
        case .rename:
            newName = host.name
            renamed = host
        case .remove: removed = host
        }
    }

    private func rename(_ host: SavedHost) {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        store.update(host.id) {
            $0.name = name
            $0.hasCustomName = true
        }
    }

    private func open(_ host: SavedHost) {
        if host.address.mode == .direct, !acceptedPlainNetwork {
            waitingForConsent = host
        } else {
            opened = host
        }
    }

    /// `-connect <address>` opens a session right away, for testing on a device.
    private func openFromLaunchArguments() {
        #if DEBUG
        guard let text = UserDefaults.standard.string(forKey: "connect"), let link = try? HostLink(parsing: text) else { return }
        opened = store.add(link)
        #endif
    }
}
