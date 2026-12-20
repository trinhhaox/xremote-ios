import AVFoundation
import Foundation
import LiveKitWebRTC
import RemoteCore
import VideoToolbox

enum PeerLinkError: Error { case setupFailed }

struct LinkStatistics: Equatable {
    var packetsReceived = 0
    var bytesReceived = 0
    var framesDecoded = 0
    var roundTripMilliseconds: Int?
    var codec: String?
}

/// One WebRTC connection: receives video and sound, and carries input on two data channels.
@MainActor
final class PeerLink: NSObject, InputTransport {
    enum Event {
        case connected, interrupted, failed
        case inputReady
        case message(Data)
        case videoTrack(LKRTCVideoTrack)
        case audioTrack(LKRTCAudioTrack)
    }

    private static let factory: LKRTCPeerConnectionFactory = {
        LKRTCInitializeSSL()
        // The audio engine module can play without opening the microphone, so the app never asks for it.
        return LKRTCPeerConnectionFactory(
            audioDeviceModuleType: .audioEngine, bypassVoiceProcessing: true,
            encoderFactory: nil, decoderFactory: LKRTCDefaultVideoDecoderFactory(), audioProcessingModule: nil
        )
    }()

    static let canDecodeH265: Bool = VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC)
        && factory.rtpReceiverCapabilities(forKind: "video").codecs.contains { $0.name.uppercased() == "H265" }

    private let connection: LKRTCPeerConnection
    private let reliable: LKRTCDataChannel
    private let fast: LKRTCDataChannel
    private let wantsAudio: Bool
    private var onEvent: ((Event) -> Void)?
    private var gathered: CheckedContinuation<Void, Never>?

    init(wantsAudio: Bool, onEvent: @escaping (Event) -> Void) throws {
        let configuration = LKRTCConfiguration()
        configuration.iceServers = []
        configuration.sdpSemantics = .unifiedPlan
        configuration.bundlePolicy = .maxBundle
        configuration.rtcpMuxPolicy = .require
        configuration.tcpCandidatePolicy = .disabled
        configuration.continualGatheringPolicy = .gatherOnce
        let constraints = LKRTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        let reliableOptions = LKRTCDataChannelConfiguration()
        let fastOptions = LKRTCDataChannelConfiguration()
        fastOptions.isOrdered = false
        fastOptions.maxRetransmits = 0

        guard let connection = Self.factory.peerConnection(with: configuration, constraints: constraints, delegate: nil),
              let reliable = connection.dataChannel(forLabel: "input", configuration: reliableOptions),
              let fast = connection.dataChannel(forLabel: "mouse", configuration: fastOptions)
        else { throw PeerLinkError.setupFailed }
        self.connection = connection
        self.reliable = reliable
        self.fast = fast
        self.wantsAudio = wantsAudio
        self.onEvent = onEvent
        super.init()
        connection.delegate = self
        reliable.delegate = self

        let receiveOnly = LKRTCRtpTransceiverInit()
        receiveOnly.direction = .recvOnly
        guard connection.addTransceiver(of: .video, init: receiveOnly) != nil else { throw PeerLinkError.setupFailed }
        if wantsAudio {
            connection.addTransceiver(of: .audio, init: receiveOnly)
        }
    }

    // MARK: Negotiation

    /// A complete offer: the host has no endpoint for later ICE candidates.
    func makeOffer() async throws -> String {
        let constraints = LKRTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        let plain: LKRTCSessionDescription = try await withCheckedThrowingContinuation { continuation in
            connection.offer(for: constraints) { description, error in
                if let description {
                    continuation.resume(returning: description)
                } else {
                    continuation.resume(throwing: error ?? PeerLinkError.setupFailed)
                }
            }
        }
        try await setLocal(LKRTCSessionDescription(type: .offer, sdp: SessionDescriptionTuning.tuned(plain.sdp)))
        await waitForCandidates()
        guard let sdp = connection.localDescription?.sdp else { throw PeerLinkError.setupFailed }
        return sdp
    }

    func accept(answer sdp: String) async throws {
        let answer = LKRTCSessionDescription(type: .answer, sdp: sdp)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.setRemoteDescription(answer) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }

    private func setLocal(_ description: LKRTCSessionDescription) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.setLocalDescription(description) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }

    private func waitForCandidates() async {
        guard connection.iceGatheringState != .complete else { return }
        let timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            self?.finishGathering()
        }
        await withCheckedContinuation { gathered = $0 }
        timeout.cancel()
    }

    private func finishGathering() {
        gathered?.resume()
        gathered = nil
    }

    func close() {
        onEvent = nil
        finishGathering()
        connection.delegate = nil
        reliable.delegate = nil
        connection.close()
    }

    // MARK: InputTransport

    var isReliableOpen: Bool { reliable.readyState == .open }
    var isFastOpen: Bool { fast.readyState == .open }
    var bufferedBytes: UInt64 { reliable.bufferedAmount + fast.bufferedAmount }

    func sendReliable(_ data: Data, isText: Bool) {
        reliable.sendData(LKRTCDataBuffer(data: data, isBinary: !isText))
    }

    func sendFast(_ data: Data) { fast.sendData(LKRTCDataBuffer(data: data, isBinary: true)) }

    func sendCommand(_ name: String) {
        guard isReliableOpen else { return }
        sendReliable(Data(name.utf8), isText: true)
    }

    // MARK: Statistics

    func statistics() async -> LinkStatistics {
        await withCheckedContinuation { continuation in
            connection.statistics { report in continuation.resume(returning: Self.summary(of: report)) }
        }
    }

    private nonisolated static func summary(of report: LKRTCStatisticsReport) -> LinkStatistics {
        var result = LinkStatistics()
        for item in report.statistics.values {
            func number(_ key: String) -> Double? { (item.values[key] as? NSNumber)?.doubleValue }
            if item.type == "inbound-rtp", item.values["kind"] as? String == "video" {
                result.packetsReceived = Int(number("packetsReceived") ?? 0)
                result.bytesReceived = Int(number("bytesReceived") ?? 0)
                result.framesDecoded = Int(number("framesDecoded") ?? 0)
                let codec = (item.values["codecId"] as? String).flatMap { report.statistics[$0] }
                result.codec = (codec?.values["mimeType"] as? String)?.split(separator: "/").last.map(String.init)
            } else if item.type == "candidate-pair", (item.values["nominated"] as? NSNumber)?.boolValue == true {
                result.roundTripMilliseconds = number("currentRoundTripTime").map { Int($0 * 1000) }
            }
        }
        return result
    }

    /// WebRTC calls its delegates on its own threads; the main queue keeps events in order.
    private nonisolated func report(_ event: Event) {
        DispatchQueue.main.async { MainActor.assumeIsolated { self.onEvent?(event) } }
    }
}

extension PeerLink: LKRTCPeerConnectionDelegate {
    nonisolated func peerConnection(_ connection: LKRTCPeerConnection, didChange state: LKRTCPeerConnectionState) {
        switch state {
        case .connected: report(.connected)
        case .disconnected: report(.interrupted)
        case .failed, .closed: report(.failed)
        default: break
        }
    }

    nonisolated func peerConnection(_ connection: LKRTCPeerConnection, didChange state: LKRTCIceGatheringState) {
        guard state == .complete else { return }
        DispatchQueue.main.async { MainActor.assumeIsolated { self.finishGathering() } }
    }

    nonisolated func peerConnection(
        _ connection: LKRTCPeerConnection, didStartReceivingOn transceiver: LKRTCRtpTransceiver
    ) {
        if let video = transceiver.receiver.track as? LKRTCVideoTrack { report(.videoTrack(video)) }
        if let audio = transceiver.receiver.track as? LKRTCAudioTrack { report(.audioTrack(audio)) }
    }

    nonisolated func peerConnection(_ connection: LKRTCPeerConnection, didChange state: LKRTCSignalingState) {}
    nonisolated func peerConnection(_ connection: LKRTCPeerConnection, didAdd stream: LKRTCMediaStream) {}
    nonisolated func peerConnection(_ connection: LKRTCPeerConnection, didRemove stream: LKRTCMediaStream) {}
    nonisolated func peerConnectionShouldNegotiate(_ connection: LKRTCPeerConnection) {}
    nonisolated func peerConnection(_ connection: LKRTCPeerConnection, didChange state: LKRTCIceConnectionState) {}
    nonisolated func peerConnection(_ connection: LKRTCPeerConnection, didGenerate candidate: LKRTCIceCandidate) {}
    nonisolated func peerConnection(_ connection: LKRTCPeerConnection, didRemove candidates: [LKRTCIceCandidate]) {}
    nonisolated func peerConnection(_ connection: LKRTCPeerConnection, didOpen channel: LKRTCDataChannel) {}
}

extension PeerLink: LKRTCDataChannelDelegate {
    nonisolated func dataChannelDidChangeState(_ channel: LKRTCDataChannel) {
        if channel.readyState == .open { report(.inputReady) }
    }

    nonisolated func dataChannel(_ channel: LKRTCDataChannel, didReceiveMessageWith buffer: LKRTCDataBuffer) {
        report(.message(buffer.data))
    }
}
