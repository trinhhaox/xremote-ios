import Foundation

public enum ConnectionMode: String, Codable, Sendable {
    /// HTTPS inside the tailnet; the tailnet identifies the caller.
    case tailscale
    /// Plain HTTP on a private network, protected by an access code.
    case direct
}

public struct HostAddress: Codable, Hashable, Sendable {
    public static let tailscalePort = 7443
    public static let directPort = 7444

    public let mode: ConnectionMode
    public let host: String
    public let port: Int

    public init(mode: ConnectionMode, host: String, port: Int) {
        self.mode = mode
        self.host = host.lowercased()
        self.port = port
    }

    /// The exact value the host expects in the `Origin` header.
    public var origin: String { "\(mode == .tailscale ? "https" : "http")://\(host):\(port)" }

    public func url(path: String) -> URL? { URL(string: origin + path) }
}

/// An address typed by the user, pasted, or read from a QR code, with the access code when the link carries one.
public struct HostLink: Equatable, Sendable {
    public enum ParseError: Error, Equatable {
        case invalid
        /// Plain HTTP would expose the access code outside a private network.
        case insecurePublicHost
    }

    public let address: HostAddress
    public let token: String?

    public init(parsing text: String) throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { throw ParseError.invalid }
        let hasScheme = trimmed.contains("://")
        guard let parts = URLComponents(string: hasScheme ? trimmed : "guess://\(trimmed)"),
              let host = parts.host?.lowercased(), !host.isEmpty, !host.contains(":"),
              parts.user == nil, parts.password == nil
        else { throw ParseError.invalid }

        let mode: ConnectionMode
        switch parts.scheme?.lowercased() {
        case "https": mode = .tailscale
        case "http": mode = .direct
        case "guess": mode = host.hasSuffix(".ts.net") ? .tailscale : .direct
        default: throw ParseError.invalid
        }
        if mode == .direct, !PrivateNetwork.contains(host) { throw ParseError.insecurePublicHost }

        let port = parts.port ?? (mode == .tailscale ? HostAddress.tailscalePort : HostAddress.directPort)
        guard (1...65535).contains(port) else { throw ParseError.invalid }
        address = HostAddress(mode: mode, host: host, port: port)
        token = mode == .direct ? Self.token(in: parts) : nil
    }

    private static func token(in parts: URLComponents) -> String? {
        if let value = parts.queryItems?.first(where: { $0.name == "token" })?.value, !value.isEmpty {
            return AccessToken.normalize(value)
        }
        let path = parts.path.split(separator: "/")
        guard path.count == 2, path[0].lowercased() == "t" else { return nil }
        return AccessToken.normalize(String(path[1]))
    }
}

public enum AccessToken {
    private static let alphabet = Set("0123456789ABCDEFGHJKMNPQRSTVWXYZ")

    /// Short codes are cleaned up the way people misread them. Longer legacy codes are returned unchanged.
    public static func normalize(_ input: String) -> String {
        let short = String(input.uppercased().compactMap { character -> Character? in
            switch character {
            case " ", "\t", "\r", "\n", "-": nil
            case "O": "0"
            case "I", "L": "1"
            default: character
            }
        })
        let isShort = short.count == 6 && short.allSatisfy(alphabet.contains)
        return isShort ? short : input.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum PrivateNetwork {
    static func contains(_ host: String) -> Bool {
        if host.hasSuffix(".local") { return true }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        let octets = parts.compactMap { UInt8($0) }
        guard parts.count == 4, octets.count == 4 else { return false }
        return switch (octets[0], octets[1]) {
        case (10, _), (192, 168), (169, 254): true
        case (172, 16...31), (100, 64...127): true
        default: false
        }
    }
}
