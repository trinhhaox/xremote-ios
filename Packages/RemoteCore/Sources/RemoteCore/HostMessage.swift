import Foundation

/// Messages the host sends on the `input` channel. Unknown ones are ignored, as the protocol asks.
public enum HostMessage: Equatable, Sendable {
    case displayConfigurationChanged
    case directionSwitched
    case sessionReplaced
    case cursorShape(String)
    case cursorEmbedded(Bool)
    /// Nil when the text is too long for a message and has to be fetched.
    case clipboardText(String?)
    case clipboardFiles([RemoteFile])

    private struct Body: Decodable {
        let type: String
        let cursor: String?
        let embedded: Bool?
        let text: String?
        let name: String?
        let size: Int64?
        let token: String?
        let files: [RemoteFile]?
    }

    public init?(_ data: Data) {
        guard data.first == UInt8(ascii: "{") else {
            self.init(name: String(decoding: data, as: UTF8.self), body: nil)
            return
        }
        guard let body = try? JSONDecoder().decode(Body.self, from: data) else { return nil }
        self.init(name: body.type, body: body)
    }

    private init?(name: String, body: Body?) {
        switch name {
        case "display-configuration-changed": self = .displayConfigurationChanged
        case "direction-switched": self = .directionSwitched
        case "session-replaced": self = .sessionReplaced
        case "cursor-shape": self = .cursorShape(body?.cursor ?? "default")
        case "cursor-embedded": self = .cursorEmbedded(body?.embedded ?? false)
        case "clipboard-text": self = .clipboardText(body?.text)
        case "clipboard-file":
            if let files = body?.files, !files.isEmpty {
                self = .clipboardFiles(files)
            } else if let name = body?.name, let size = body?.size, let token = body?.token {
                self = .clipboardFiles([RemoteFile(name: name, size: size, token: token)])
            } else {
                return nil
            }
        default: return nil
        }
    }
}
