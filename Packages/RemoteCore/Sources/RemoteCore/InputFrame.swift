import Foundation

public struct KeyModifiers: OptionSet, Hashable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let shift = KeyModifiers(rawValue: 1)
    public static let control = KeyModifiers(rawValue: 2)
    public static let option = KeyModifiers(rawValue: 4)
    public static let command = KeyModifiers(rawValue: 8)
    public static let capsLock = KeyModifiers(rawValue: 16)
}

public enum MouseButton: UInt8, Sendable {
    case left = 0, middle, right, back, forward
}

/// A position within the captured display, 0...1 on both axes, origin at the top left.
public struct ScreenPoint: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
    public static let center = ScreenPoint(x: 0.5, y: 0.5)
    public var clamped: ScreenPoint { ScreenPoint(x: min(max(x, 0), 1), y: min(max(y, 0), 1)) }
}

/// Binary input frames, section 8 of the protocol document. All numbers are little-endian.
public enum InputFrame {
    public static func move(to point: ScreenPoint, modifiers: KeyModifiers, sequence: UInt32) -> Data {
        var data = Data([0x01, modifiers.rawValue])
        data.append(point)
        data.append(littleEndian: sequence)
        return data
    }

    public static func button(
        _ button: MouseButton, isDown: Bool, at point: ScreenPoint, modifiers: KeyModifiers, sequence: UInt32
    ) -> Data {
        var data = Data([isDown ? 0x02 : 0x03, modifiers.rawValue, button.rawValue])
        data.append(point)
        data.append(littleEndian: sequence)
        return data
    }

    /// Positive values scroll right and down. Returns nil when a delta is not finite.
    public static func wheel(
        deltaX: Double, deltaY: Double, at point: ScreenPoint?, modifiers: KeyModifiers, isPixel: Bool = true
    ) -> Data? {
        let (x, y) = (Float(deltaX), Float(deltaY))
        guard x.isFinite, y.isFinite else { return nil }
        let flags: UInt8 = (isPixel ? 1 : 0) | (point == nil ? 0 : 2)
        var data = Data([0x04, modifiers.rawValue, flags])
        data.append(point ?? ScreenPoint(x: 0, y: 0))
        data.append(littleEndian: x.bitPattern)
        data.append(littleEndian: y.bitPattern)
        return data
    }

    /// `code` is a W3C `KeyboardEvent.code` name. Returns nil when its length cannot be encoded.
    public static func key(_ code: String, isDown: Bool, isRepeat: Bool = false, modifiers: KeyModifiers) -> Data? {
        let name = Data(code.utf8)
        guard let length = UInt8(exactly: name.count), length > 0 else { return nil }
        return Data([isDown ? 0x05 : 0x06, modifiers.rawValue, isRepeat ? 1 : 0, length]) + name
    }
}

/// One counter shared by move and button frames: starts at 1, and wraps to 1 because 0 means "unsequenced".
public struct SequenceCounter: Sendable {
    public private(set) var last: UInt32
    public init(last: UInt32 = 0) { self.last = last }

    public mutating func next() -> UInt32 {
        last = last == .max ? 1 : last + 1
        return last
    }
}

private extension Data {
    mutating func append<T: FixedWidthInteger>(littleEndian value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }

    mutating func append(_ point: ScreenPoint) {
        for value in [point.clamped.x, point.clamped.y] {
            append(littleEndian: UInt16((value * 65535).rounded(.toNearestOrAwayFromZero)))
        }
    }
}
