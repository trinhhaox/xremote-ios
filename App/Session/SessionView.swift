import PhotosUI
import RemoteCore
import SwiftUI

struct SessionView: View {
    @State private var session: RemoteSession
    @State private var composer = TextComposer()
    @State private var isPickingFiles = false
    @State private var isPickingPhotos = false
    @State private var isShowingTransfers = false
    @State private var photos: [PhotosPickerItem] = []
    @Environment(TailscaleControl.self) private var tailscale
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingKey.pointerMode) private var mode = PointerMode.trackpad
    @AppStorage(SettingKey.pointerSpeed) private var speed = 1.4
    @AppStorage(SettingKey.showsMouse) private var showsMouse = true
    @State private var screen = ScreenHandle()
    @State private var isPanelOpen = false
    @State private var isShowingGuide = false
    @AppStorage(SettingKey.hasSeenGuide) private var hasSeenGuide = false
    @AppStorage(SettingKey.showsStatistics) private var showsStatistics = false

    init(host: SavedHost, store: HostStore) {
        _session = State(initialValue: RemoteSession(host: host, store: store))
    }

    var body: some View {
        VStack(spacing: 0) {
            RemoteScreen(session: session, composer: composer, mode: mode, speed: speed, showsMouse: showsMouse, handle: screen)
                .ignoresSafeArea(.container)
            if composer.isActive { KeyBar(composer: composer, platform: session.platform) }
        }
        .background(.black)
        .overlay(alignment: .top) { notices }
        .overlay(alignment: .bottomTrailing) { controls }
        .overlay {
            if !session.phase.showsVideo { SessionStatusView(session: session, onClose: close).transition(.opacity) }
        }
        .overlay(alignment: .top) {
            if session.phase.showsVideo {
                TransferBanner(transfers: session.transfers) { isShowingTransfers = true }.padding(.top, showsStatistics ? 40 : 8)
            }
        }
        .fileImporter(isPresented: $isPickingFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case let .success(files) = result { session.transfers.send(files: files) }
        }
        .photosPicker(isPresented: $isPickingPhotos, selection: $photos, maxSelectionCount: 30)
        .onChange(of: photos) { _, picked in
            guard !picked.isEmpty else { return }
            session.transfers.send(photos: picked)
            photos = []
        }
        .sheet(isPresented: $isShowingTransfers) { TransferListView(transfers: session.transfers).preferredColorScheme(.dark) }
        .sheet(isPresented: Bindable(tailscale).isShowingHelp) { TailscaleHelpView().preferredColorScheme(.dark) }
        .sheet(isPresented: $isShowingGuide) { GestureGuideView().preferredColorScheme(.dark) }
        .animation(.smooth(duration: 0.35), value: session.phase.showsVideo)
        .environment(\.colorScheme, .dark)
        .persistentSystemOverlays(.hidden)
        .statusBarHidden()
        .defersSystemGestures(on: .all)
        .onAppear {
            composer.session = session
            UIApplication.shared.isIdleTimerDisabled = true
            session.start()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            session.stop()
            session.transfers.cancel()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: suspend()
            case .active: session.resume()
            default: session.input?.releaseAll()
            }
        }
        .onChange(of: session.phase) { _, phase in
            if !phase.showsVideo {
                composer.hide()
                isPanelOpen = false
            } else if !hasSeenGuide {
                hasSeenGuide = true
                isShowingGuide = true
            }
        }
    }

    @ViewBuilder private var controls: some View {
        if session.phase.showsVideo, !composer.isActive {
            if isPanelOpen {
                ZStack(alignment: .bottomTrailing) {
                    Color.black.opacity(0.25).ignoresSafeArea().onTapGesture { setPanel(open: false) }.accessibilityHidden(true)
                    ControlPanel(
                        session: session, mode: $mode, showsMouse: $showsMouse, showsStatistics: $showsStatistics,
                        perform: perform, onClose: { setPanel(open: false) }
                    )
                    .padding(12)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.3, anchor: .bottomTrailing).combined(with: .opacity))
                }
            } else {
                // The mouse sits at the edge, under the right thumb.
                HStack(alignment: .bottom, spacing: 12) {
                    ControlBar(onKeyboard: composer.toggleKeyboard) { setPanel(open: true) }
                    if showsMouse, session.canControl {
                        VirtualMouse(screen: screen).frame(width: VirtualMouseView.size.width, height: VirtualMouseView.size.height)
                    }
                }
                .padding()
                .transition(.opacity)
            }
        }
    }

    private func setPanel(open: Bool) {
        withAnimation(.spring(response: 0.32, dampingFraction: 1)) { isPanelOpen = open }
    }

    private var notices: some View {
        VStack(spacing: 6) {
            if showsStatistics, session.phase.showsVideo { statistics }
            if session.phase.showsVideo, !session.canControl {
                Text("Chỉ xem được: máy tính chưa cấp quyền Trợ năng cho Xremote.").noticeStyle()
            }
            if session.pasteFailed { Text("Không dán được sang máy tính.").noticeStyle() }
            if !composer.preview.isEmpty { Text(composer.preview).font(.body).noticeStyle() }
        }
        .padding(.top, 8)
        .allowsHitTesting(false)
    }

    private var statistics: some View {
        let parts: [String] = [
            "\(Int(session.videoSize.width))×\(Int(session.videoSize.height))", session.statistics.codec ?? "",
            "\(session.framesPerSecond) fps", session.megabitsPerSecond.formatted(.number.precision(.fractionLength(1))) + " Mbps",
            session.statistics.roundTripMilliseconds.map { "\($0) ms" } ?? ""
        ]
        return Text(parts.filter { !$0.isEmpty }.joined(separator: " · ")).monospacedDigit().noticeStyle()
    }

    private func perform(_ action: PanelAction) {
        setPanel(open: false)
        switch action {
        case .paste: session.pasteToComputer()
        case .files: isPickingFiles = true
        case .photos: isPickingPhotos = true
        case .transfers: isShowingTransfers = true
        case .guide: isShowingGuide = true
        case .disconnect: close()
        }
    }

    private func close() { dismiss() }

    /// Asks iOS for a moment to release keys and close the session before the app is frozen.
    private func suspend() {
        guard let closing = session.suspend() else { return }
        let application = UIApplication.shared
        var id = UIBackgroundTaskIdentifier.invalid
        func end() {
            if id != .invalid { application.endBackgroundTask(id) }
            id = .invalid
        }
        id = application.beginBackgroundTask { end() }
        Task {
            await closing.value
            end()
        }
    }
}

private extension View {
    func noticeStyle() -> some View {
        font(.caption).foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 5)
            .background(.black.opacity(0.6), in: .capsule)
    }
}
