import Foundation

public struct HostDevice: Decodable, Sendable {
    public let service: String
    public let name: String
    public let deviceType: String?
    /// Network cards of the computer, needed to wake it later. Only sent over Tailscale.
    public let lan: [WakeTarget]?
    /// Kept for compatibility: every supported host reports this service name.
    public var isSupported: Bool { service == "tailremote" }
}

public struct WakeTarget: Codable, Hashable, Sendable {
    public let mac: String
    public let broadcast: String?

    public init(mac: String, broadcast: String?) {
        self.mac = mac
        self.broadcast = broadcast
    }
}

/// A file copied on the computer. The name comes from the other side, so only its last path component is used.
public struct RemoteFile: Decodable, Hashable, Identifiable, Sendable {
    public let name: String
    public let size: Int64
    public let token: String
    public var id: String { token }

    public init(name: String, size: Int64, token: String) {
        self.name = name
        self.size = size
        self.token = token
    }

    public var safeName: String {
        let last = name.split(whereSeparator: { "/\\:\0".contains($0) }).last.map(String.init) ?? ""
        return last.isEmpty || last.allSatisfy { $0 == "." } ? "file" : String(last.prefix(120))
    }
}

public struct UploadedFile: Decodable, Sendable {
    public let name: String
    public let size: Int64
}

public struct HostDisplay: Decodable, Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let width: Int
    public let height: Int
    public let primary: Bool?
}

public enum VideoCodec: String, Codable, Sendable {
    case h264 = "H264"
    case h265 = "H265"
}

public struct HostStatus: Decodable, Sendable {
    public let name: String
    public let platform: String?
    public let displays: [HostDisplay]
    public let codecs: [String]?
    public let sameDevice: Bool?
    public let screenRecording: Bool?
    public let accessibility: Bool?
    public let displayError: String?

    public var supportsH265: Bool { codecs?.contains(VideoCodec.h265.rawValue) ?? false }

    public func preferredDisplay(lastUsed: String?) -> HostDisplay? {
        displays.first { $0.id == lastUsed } ?? displays.first { $0.primary == true } ?? displays.first
    }
}

public struct OfferRequest: Encodable, Equatable, Sendable {
    public var sdp: String
    public var displayID: String
    public var fps: Int
    public var audio: Bool
    public var clientId: String
    public var showCursor = false
    public var maxBitrateMbps: Int?
    public var codec: VideoCodec?
    public var preferredCodec: VideoCodec?
    public var hevcLevel: Int?
    public var switchDirection: Bool?

    public init(sdp: String, displayID: String, fps: Int, audio: Bool, clientId: String) {
        self.sdp = sdp
        self.displayID = displayID
        self.fps = fps
        self.audio = audio
        self.clientId = clientId
    }
}

public struct OfferAnswer: Decodable, Sendable {
    public let sessionID: String
    public let sdp: String
}

struct DisplayChange: Encodable { let displayId: String }

struct StreamChange: Encodable {
    let fps: Int
    let updateBitrate = true
    let maxBitrateMbps: Int?
}

public enum HostError: Error, Equatable, Sendable {
    case authRequired
    case tooManyAttempts(retryAfter: Int?)
    case busy(retryAfter: Int?)
    case reverseControl
    case notFound
    case unsupportedHost
    case unreachable
    case rejected(status: Int, message: String?)

    /// Any answer from the host other than "busy" is final: repeating the request would not change it.
    public var isRetryable: Bool {
        switch self {
        case .unreachable, .busy: true
        case let .rejected(status, _): status >= 500
        default: false
        }
    }
}
