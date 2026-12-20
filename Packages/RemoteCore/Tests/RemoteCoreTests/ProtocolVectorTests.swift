import Foundation
import Testing
@testable import RemoteCore

private struct Vectors: Decodable {
    struct Frame: Decodable {
        let name, type, hex: String
        let modifiers: UInt8
        let x, y, dx, dy: Double?
        let seq: UInt32?
        let button, flags: UInt8?
        let code: String?
        let `repeat`: Bool?
    }
    struct Step: Decodable { let previous, next: UInt32 }
    struct Token: Decodable { let input, normalized: String }
    struct Link: Decodable { let input, mode, origin: String; let token: String? }
    let frames: [Frame]
    let sequence: [Step]
    let tokens: [Token]
    let links: [Link]

    static func load() throws -> Vectors {
        let url = try #require(Bundle.module.url(forResource: "Resources/test-vectors", withExtension: "json"))
        return try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: url))
    }
}

@Suite struct ProtocolVectorTests {
    @Test func framesMatch() throws {
        for frame in try Vectors.load().frames {
            let point = ScreenPoint(x: frame.x ?? 0, y: frame.y ?? 0)
            let modifiers = KeyModifiers(rawValue: frame.modifiers)
            let data: Data? = switch frame.type {
            case "move": InputFrame.move(to: point, modifiers: modifiers, sequence: frame.seq!)
            case "down", "up":
                InputFrame.button(MouseButton(rawValue: frame.button!)!, isDown: frame.type == "down", at: point,
                                  modifiers: modifiers, sequence: frame.seq!)
            case "wheel":
                InputFrame.wheel(deltaX: frame.dx!, deltaY: frame.dy!, at: frame.flags! & 2 == 0 ? nil : point,
                                 modifiers: modifiers, isPixel: frame.flags! & 1 != 0)
            default:
                InputFrame.key(frame.code!, isDown: frame.type == "keydown", isRepeat: frame.repeat!, modifiers: modifiers)
            }
            #expect(data?.map { String(format: "%02x", $0) }.joined() == frame.hex, "\(frame.name)")
        }
    }

    @Test func sequenceWraps() throws {
        for step in try Vectors.load().sequence {
            var counter = SequenceCounter(last: step.previous)
            #expect(counter.next() == step.next)
        }
    }

    @Test func tokensNormalize() throws {
        for token in try Vectors.load().tokens { #expect(AccessToken.normalize(token.input) == token.normalized) }
        #expect(AccessToken.normalize("legacy-Long_Token") == "legacy-Long_Token")
    }

    @Test func linksParse() throws {
        for link in try Vectors.load().links {
            let parsed = try HostLink(parsing: link.input)
            #expect(parsed.address.origin == link.origin)
            #expect(parsed.address.mode.rawValue == link.mode)
            #expect(parsed.token == link.token)
        }
    }

    @Test func typedAddressesGetDefaults() throws {
        #expect(try HostLink(parsing: " 192.168.1.20 ").address.origin == "http://192.168.1.20:7444")
        #expect(try HostLink(parsing: "May-A.example.ts.net").address.origin == "https://may-a.example.ts.net:7443")
        #expect(try HostLink(parsing: "10.0.0.5:9000").address.port == 9000)
    }

    @Test(arguments: ["", "ftp://192.168.1.2", "http://a b", "http://u:p@192.168.1.2", "192.168.1.2:99999"])
    func badAddressesFail(_ text: String) {
        #expect(throws: HostLink.ParseError.invalid) { try HostLink(parsing: text) }
    }

    @Test(arguments: ["http://8.8.8.8", "http://example.com", "172.32.0.1", "192.168.1.20.evil.com"])
    func publicPlainHTTPIsRefused(_ text: String) {
        #expect(throws: HostLink.ParseError.insecurePublicHost) { try HostLink(parsing: text) }
    }

    @Test func invalidFramesAreNotBuilt() {
        #expect(InputFrame.wheel(deltaX: .nan, deltaY: 0, at: nil, modifiers: []) == nil)
        #expect(InputFrame.key("", isDown: true, modifiers: []) == nil)
        #expect(InputFrame.key(String(repeating: "a", count: 256), isDown: true, modifiers: []) == nil)
    }
}
