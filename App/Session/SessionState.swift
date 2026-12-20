import Foundation
import RemoteCore

enum SessionEnd: Equatable {
    case replaced
    case directionSwitched
    case sameDevice
    case noDisplay
    case screenRecordingOff
    case unsupportedHost
    case unreachable
    case tooManyAttempts(retryAfter: Int?)
    case rejected(String?)
}

enum SessionPhase: Equatable {
    case connecting
    case live
    case reconnecting
    /// The app is in the background; the session starts again when it returns.
    case suspended
    case needsCode(wasWrong: Bool)
    /// The host is controlling this device and will only let go if the user agrees.
    case confirmsTakeover
    case ended(SessionEnd)

    var showsVideo: Bool { self == .live }
}
