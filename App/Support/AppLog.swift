import OSLog

/// Never log access codes, cookies, SDP or typed text.
enum AppLog {
    static let session = Logger(subsystem: "vn.xox.xremote.ios", category: "session")

    /// Progress without personal data, visible with `devicectl device process launch --console`.
    static func trace(_ text: @autoclosure () -> String) {
        #if DEBUG
        print("[xremote]", text())
        #endif
    }
}
