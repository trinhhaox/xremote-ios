import Foundation
import LiveKitWebRTC
import Observation
import RemoteCore

/// Keeps one host on screen: connects, watches the link, and reconnects when that can help.
@MainActor
@Observable
final class RemoteSession {
    private(set) var phase: SessionPhase = .connecting {
        didSet { AppLog.trace("phase \(phase)") }
    }
    private(set) var status: HostStatus?
    private(set) var displayID: String?
    private(set) var videoTrack: LKRTCVideoTrack?
    private(set) var videoSize = CGSize.zero
    private(set) var cursorShape = "default"
    private(set) var isCursorInVideo = false
    private(set) var statistics = LinkStatistics()
    private(set) var framesPerSecond = 0
    private(set) var megabitsPerSecond = 0.0
    private(set) var isSoundOn: Bool

    @ObservationIgnored private(set) var input: InputSender?
    @ObservationIgnored let host: SavedHost
    /// Where the pointer was drawn last; a new connection continues from there.
    @ObservationIgnored private var pointer = ScreenPoint.center
    let transfers: FileTransfers
    private(set) var pasteFailed = false
    @ObservationIgnored private let store: HostStore
    @ObservationIgnored private let settings: StreamSettings
    @ObservationIgnored private let client: HostClient
    @ObservationIgnored private var link: PeerLink?
    @ObservationIgnored private var monitor: FrameMonitor?
    @ObservationIgnored private var audioTrack: LKRTCAudioTrack?
    @ObservationIgnored private var remoteID: String?
    @ObservationIgnored private var policy = ReconnectPolicy()
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var watch: Task<Void, Never>?
    @ObservationIgnored private var grace: Task<Void, Never>?
    @ObservationIgnored private var textQueue: Task<Void, Never>?
    @ObservationIgnored private var undecodedH265Sessions = 0
    @ObservationIgnored private var recoveriesLeft = 2

    init(host: SavedHost, store: HostStore, settings: StreamSettings = .current) {
        self.host = host
        self.store = store
        self.settings = settings
        isSoundOn = settings.isSoundOn
        displayID = host.lastDisplayID
        let client = HostClient(address: host.address, token: store.token(for: host.address))
        self.client = client
        transfers = FileTransfers(client: client)
    }

    var platform: String { status?.platform ?? host.platform ?? "macos" }
    var canControl: Bool { status?.accessibility ?? true }

    // MARK: Lifecycle

    func start() {
        policy.reset()
        recoveriesLeft = 2
        connect(as: .connecting)
    }

    func takeOver() { connect(as: .connecting, takesOver: true) }

    func submit(code: String) {
        phase = .connecting
        work?.cancel()
        work = Task {
            do {
                let token = try await client.signIn(code: code)
                store.save(token: token, for: host.address)
                connect(as: .connecting)
            } catch HostError.authRequired {
                phase = .needsCode(wasWrong: true)
            } catch {
                handle(error)
            }
        }
    }

    /// Closes the session; the returned task ends when the host has been told.
    @discardableResult
    func stop() -> Task<Void, Never> {
        work?.cancel()
        return tearDown()
    }

    func suspend() -> Task<Void, Never>? {
        switch phase {
        case .connecting, .live, .reconnecting:
            let closing = stop()
            phase = .suspended
            return closing
        default:
            return nil
        }
    }

    func resume() {
        if phase == .suspended { start() }
    }

    private func connect(as newPhase: SessionPhase, takesOver: Bool = false, after delay: TimeInterval = 0) {
        work?.cancel()
        let closing = tearDown()
        phase = newPhase
        work = Task {
            await closing.value
            do {
                if delay > 0 { try await Task.sleep(for: .seconds(delay)) }
                try await open(takesOver: takesOver)
            } catch {
                handle(error)
            }
        }
    }

    private func open(takesOver: Bool) async throws {
        let device = try await client.device()
        let status = try await client.status()
        try Task.checkCancellation()
        self.status = status
        if status.sameDevice == true { return finish(.sameDevice) }
        if status.screenRecording == false { return finish(.screenRecordingOff) }
        guard let display = status.preferredDisplay(lastUsed: displayID) else { return finish(.noDisplay) }
        displayID = display.id
        store.update(host.id) {
            $0.name = $0.hasCustomName ? $0.name : status.name
            $0.platform = status.platform
            $0.lan = device.lan ?? $0.lan
            $0.lastDisplayID = display.id
            $0.lastConnected = .now
        }

        let link = try PeerLink(wantsAudio: isSoundOn) { [weak self] in self?.receive($0) }
        self.link = link
        input = InputSender(transport: link, position: pointer)
        let sdp = try await link.makeOffer()
        try Task.checkCancellation()
        var offer = OfferRequest(
            sdp: sdp, displayID: display.id, fps: settings.fps, audio: isSoundOn, clientId: store.clientID
        )
        offer.maxBitrateMbps = settings.maxBitrateMbps
        offer.codec = settings.codec.forced
        offer.switchDirection = takesOver ? true : nil
        if settings.codec == .automatic, status.supportsH265, PeerLink.canDecodeH265, undecodedH265Sessions < 2 {
            offer.preferredCodec = .h265
        }
        if offer.codec == .h265 || offer.preferredCodec == .h265 {
            offer.hevcLevel = SessionDescriptionTuning.minimumH265Level
        }

        // Not cancelled with us: if the host did create a session, it has to be closed again.
        let request = Task { [client, offer] in try await client.open(offer) }
        let answer = try await request.value
        guard !Task.isCancelled else {
            try? await client.close(session: answer.sessionID)
            throw CancellationError()
        }
        remoteID = answer.sessionID
        try await link.accept(answer: answer.sdp)
        try Task.checkCancellation()
        startWatching()
    }

    private func tearDown() -> Task<Void, Never> {
        input?.releaseAll()
        pointer = input?.position ?? pointer
        watch?.cancel()
        grace?.cancel()
        textQueue?.cancel()
        textQueue = nil
        if let monitor { videoTrack?.remove(monitor) }
        monitor = nil
        videoTrack = nil
        audioTrack = nil
        input = nil
        let oldLink = link
        let oldID = remoteID
        link = nil
        remoteID = nil
        return Task { [client] in
            // Lets the final key and button releases leave before the connection closes.
            if oldLink != nil { try? await Task.sleep(for: .milliseconds(40)) }
            if let oldID { try? await client.close(session: oldID) }
            oldLink?.close()
        }
    }

    private func finish(_ end: SessionEnd) {
        _ = tearDown()
        phase = .ended(end)
    }

    // MARK: Failures

    private func handle(_ error: Error) {
        AppLog.trace("error \(error)")
        if error is CancellationError || Task.isCancelled { return }
        switch error as? HostError {
        case .authRequired:
            _ = tearDown()
            phase = .needsCode(wasWrong: false)
        case .reverseControl:
            _ = tearDown()
            phase = .confirmsTakeover
        case .unsupportedHost: finish(.unsupportedHost)
        case let .tooManyAttempts(retryAfter): finish(.tooManyAttempts(retryAfter: retryAfter))
        case let .rejected(status, message) where status < 500: finish(.rejected(message))
        case .notFound where recoveriesLeft > 0:
            recoveriesLeft -= 1
            retry()
        case .notFound: finish(.rejected(nil))
        case let .busy(retryAfter): retry(atLeast: TimeInterval(retryAfter ?? 5))
        default: retry()
        }
    }

    private func retry(atLeast minimum: TimeInterval = 0) {
        // A computer that never answered is probably off; one that just dropped out deserves more patience.
        if phase == .connecting, policy.attempt >= 3 { return finish(.unreachable) }
        guard let delay = policy.nextDelay() else { return finish(.unreachable) }
        connect(as: phase == .connecting ? .connecting : .reconnecting, after: max(delay, minimum))
    }

    /// Asks for a picture when none arrives, then starts over; also measures the stream once a second.
    private func startWatching() {
        watch?.cancel()
        watch = Task {
            var liveSeconds = 0
            var waiting = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let link, !Task.isCancelled else { return }
                let latest = await link.statistics()
                guard !Task.isCancelled else { return }
                framesPerSecond = max(0, latest.framesDecoded - statistics.framesDecoded)
                megabitsPerSecond = Double(max(0, latest.bytesReceived - statistics.bytesReceived)) * 8 / 1_000_000
                statistics = latest
                AppLog.trace("\(latest.codec ?? "-") \(videoSize) fps=\(framesPerSecond) Mbps=\(megabitsPerSecond) rtt=\(latest.roundTripMilliseconds ?? -1) packets=\(latest.packetsReceived) input=\(link.isReliableOpen)/\(link.isFastOpen) sound=\(audioTrack != nil)")
                if phase == .live {
                    liveSeconds += 1
                    if liveSeconds == 10 {
                        policy.reset()
                        recoveriesLeft = 2
                    }
                } else {
                    waiting += 1
                    if waiting == 2 { link.sendCommand("request-keyframe") }
                    if waiting >= 15 || (waiting >= 5 && link.isReliableOpen) { return recoverMissingPicture(latest) }
                }
            }
        }
    }

    private func recoverMissingPicture(_ latest: LinkStatistics) {
        if latest.codec?.uppercased() == "H265", latest.packetsReceived > 0, latest.framesDecoded == 0 {
            undecodedH265Sessions += 1
        }
        guard recoveriesLeft > 0 else { return finish(.unreachable) }
        recoveriesLeft -= 1
        retry()
    }

    // MARK: Events

    private func receive(_ event: PeerLink.Event) {
        switch event {
        case .connected:
            grace?.cancel()
        case .interrupted:
            grace?.cancel()
            grace = Task {
                try? await Task.sleep(for: .seconds(1.5))
                if !Task.isCancelled { reconnect() }
            }
        case .failed:
            reconnect()
        case .inputReady:
            if phase == .live { link?.sendCommand("video-ready") }
        case let .message(data):
            HostMessage(data).map(receive)
        case let .videoTrack(track):
            attach(track)
        case let .audioTrack(track):
            audioTrack = track
            SoundOutput.activate()
        }
    }

    private func reconnect() {
        phase = .reconnecting
        retry()
    }

    private func attach(_ track: LKRTCVideoTrack) {
        statistics = LinkStatistics()
        let monitor = FrameMonitor(
            onFirstFrame: { [weak self, weak track] in
                guard let self, let track, self.videoTrack === track else { return }
                self.phase = .live
                self.link?.sendCommand("video-ready")
            },
            onSize: { [weak self] in self?.videoSize = $0 }
        )
        self.monitor = monitor
        videoTrack = track
        track.add(monitor)
    }

    private func receive(_ message: HostMessage) {
        switch message {
        case .sessionReplaced: finish(.replaced)
        case .directionSwitched: finish(.directionSwitched)
        case let .cursorShape(name): cursorShape = name
        case let .cursorEmbedded(isEmbedded): isCursorInVideo = isEmbedded
        case .displayConfigurationChanged: reloadDisplays()
        case let .clipboardText(text): receiveClipboard(text)
        case let .clipboardFiles(files): transfers.offer(files)
        }
    }

    private func reloadDisplays() {
        Task {
            guard let latest = try? await client.status() else { return }
            status = latest
            if !latest.displays.contains(where: { $0.id == displayID }), let next = latest.preferredDisplay(lastUsed: nil) {
                show(next)
            }
        }
    }

    // MARK: User actions

    func show(_ display: HostDisplay) {
        guard display.id != displayID, let remoteID else { return }
        input?.releaseAll()
        let previous = displayID
        displayID = display.id
        Task {
            do {
                try await client.changeDisplay(session: remoteID, to: display.id)
                store.update(host.id) { $0.lastDisplayID = display.id }
            } catch {
                if self.remoteID == remoteID { displayID = previous }
            }
        }
    }

    func toggleSound() {
        isSoundOn.toggle()
        StreamSettings.setSound(isSoundOn)
        if let audioTrack {
            audioTrack.isEnabled = isSoundOn
        } else if isSoundOn, phase == .live {
            // The session was opened without sound, so it has to be negotiated again.
            connect(as: .reconnecting)
        }
    }

    // MARK: Clipboard

    private func receiveClipboard(_ text: String?) {
        guard UserDefaults.standard.bool(forKey: SettingKey.copiesClipboard) else { return }
        if let text { return Clipboard.write(text) }
        Task {
            if let text = try? await client.clipboard(), !text.isEmpty { Clipboard.write(text) }
        }
    }

    /// Puts this device's text on the computer's clipboard, then presses the paste shortcut there.
    func pasteToComputer() {
        guard let text = Clipboard.read(), !text.isEmpty else { return }
        Task {
            do {
                try await client.setClipboard(text)
                input?.tap("KeyV", with: platform == "macos" ? .command : .control)
            } catch {
                pasteFailed = true
                try? await Task.sleep(for: .seconds(3))
                pasteFailed = false
            }
        }
    }

    // MARK: Typing

    func type(_ text: String) {
        guard platform == "linux" else {
            input?.type(text)
            return
        }
        for step in LinuxTextStep.plan(text) { enqueue(step) }
    }

    /// Keeps key strokes and clipboard pastes in order on Linux hosts.
    private func enqueue(_ step: LinuxTextStep) {
        let previous = textQueue
        textQueue = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            switch step {
            case let .keys(strokes):
                strokes.forEach { input?.tap($0.code, with: $0.needsShift ? .shift : []) }
            case let .paste(text):
                guard (try? await client.setClipboard(text)) != nil, !Task.isCancelled else { return }
                input?.tap("KeyV", with: .control)
                // The target program reads the clipboard after the key arrives.
                try? await Task.sleep(for: .milliseconds(120))
            }
        }
    }
}
