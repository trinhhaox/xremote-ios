import Foundation
import RemoteCore

enum QualityChoice: String, CaseIterable, Identifiable {
    case automatic, high, dataSaver
    var id: Self { self }
}

enum CodecChoice: String, CaseIterable, Identifiable {
    case automatic, h264, h265
    var id: Self { self }

    var forced: VideoCodec? {
        switch self {
        case .automatic: nil
        case .h264: .h264
        case .h265: .h265
        }
    }
}

enum PointerMode: String, CaseIterable, Identifiable {
    case trackpad, touch
    var id: Self { self }
}

enum SettingKey {
    static let fps = "stream.fps"
    static let quality = "stream.quality"
    static let codec = "stream.codec"
    static let sound = "stream.sound"
    static let pointerMode = "pointer.mode"
    static let pointerSpeed = "pointer.speed"
    static let showsMouse = "pointer.virtualMouse"
    static let copiesClipboard = "clipboard.fromComputer"
    static let showsStatistics = "session.showsStatistics"
    static let hasTailscaleShortcut = "tailscale.hasShortcut"
    static let hasSeenGuide = "guide.seen"
    static let acceptedPlainNetwork = "direct.acceptedWarning"
    static let language = "app.language"
}

/// The values a session starts with.
struct StreamSettings {
    var fps: Int
    var quality: QualityChoice
    var codec: CodecChoice
    var isSoundOn: Bool

    static var current: StreamSettings {
        let defaults = UserDefaults.standard
        let fps = defaults.integer(forKey: SettingKey.fps)
        return StreamSettings(
            fps: [30, 60, 120].contains(fps) ? fps : 60,
            quality: defaults.string(forKey: SettingKey.quality).flatMap(QualityChoice.init) ?? .automatic,
            codec: defaults.string(forKey: SettingKey.codec).flatMap(CodecChoice.init) ?? .automatic,
            isSoundOn: defaults.object(forKey: SettingKey.sound) as? Bool ?? true
        )
    }

    static func setSound(_ isOn: Bool) { UserDefaults.standard.set(isOn, forKey: SettingKey.sound) }

    var maxBitrateMbps: Int? {
        switch quality {
        case .automatic: nil
        case .high: 50
        case .dataSaver: 3
        }
    }
}
