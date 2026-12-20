import Foundation

/// Adjusts our own offer so the host may send the full resolution and stereo sound.
public enum SessionDescriptionTuning {
    /// H.264 level 5.2 and H.265 level 5.1 cover a 4K-class display at 60 fps on every iPhone that runs iOS 17.
    public static let minimumH264Level = 0x34
    public static let minimumH265Level = 153

    public static func tuned(_ sdp: String) -> String {
        let newline = sdp.contains("\r\n") ? "\r\n" : "\n"
        let lines = sdp.components(separatedBy: newline)
        let codecs = payloadNames(in: lines)
        return lines.map { line in
            guard line.hasPrefix("a=fmtp:"), let space = line.firstIndex(of: " ") else { return line }
            let payload = String(line[line.index(line.startIndex, offsetBy: 7)..<space])
            let parameters = line[line.index(after: space)...].split(separator: ";").map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            guard let changed = tune(parameters, codec: codecs[payload]) else { return line }
            return "a=fmtp:\(payload) \(changed.joined(separator: ";"))"
        }.joined(separator: newline)
    }

    private static func tune(_ parameters: [String], codec: String?) -> [String]? {
        switch codec {
        case "h264":
            return parameters.map { parameter in
                guard let value = parameter.value(of: "profile-level-id"), value.count == 6,
                      let level = Int(value.suffix(2), radix: 16), level < minimumH264Level else { return parameter }
                return "profile-level-id=\(value.prefix(4))\(String(minimumH264Level, radix: 16))"
            }
        case "h265":
            return parameters.map { parameter in
                guard let value = parameter.value(of: "level-id"), let level = Int(value), level < minimumH265Level
                else { return parameter }
                return "level-id=\(minimumH265Level)"
            }
        case "opus":
            return parameters.contains { $0.hasPrefix("stereo=") } ? nil : parameters + ["stereo=1"]
        default:
            return nil
        }
    }

    private static func payloadNames(in lines: [String]) -> [String: String] {
        lines.reduce(into: [:]) { result, line in
            guard line.hasPrefix("a=rtpmap:") else { return }
            let parts = line.dropFirst("a=rtpmap:".count).split(separator: " ", maxSplits: 1)
            guard parts.count == 2, let name = parts[1].split(separator: "/").first else { return }
            result[String(parts[0])] = name.lowercased()
        }
    }
}

private extension String {
    func value(of name: String) -> String? {
        hasPrefix(name + "=") ? String(dropFirst(name.count + 1)) : nil
    }
}
