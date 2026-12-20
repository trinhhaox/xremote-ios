import Foundation

public struct KeyStroke: Equatable, Sendable {
    public let code: String
    public let needsShift: Bool
}

/// W3C `KeyboardEvent.code` names, looked up by character (US layout) or by USB HID usage.
public enum KeyCode {
    private static let modifierCodes: [(KeyModifiers, String)] = [
        (.control, "ControlLeft"), (.option, "AltLeft"), (.shift, "ShiftLeft"), (.command, "MetaLeft")
    ]

    static func codes(for modifiers: KeyModifiers) -> [String] {
        modifierCodes.filter { modifiers.contains($0.0) }.map(\.1)
    }

    static func modifier(for code: String) -> KeyModifiers {
        switch code {
        case "ShiftLeft", "ShiftRight": .shift
        case "ControlLeft", "ControlRight": .control
        case "AltLeft", "AltRight": .option
        case "MetaLeft", "MetaRight": .command
        default: []
        }
    }

    public static func isModifier(_ code: String) -> Bool { code == "CapsLock" || !modifier(for: code).isEmpty }

    public static func stroke(for character: Character) -> KeyStroke? { strokes[character] }

    private static let strokes: [Character: KeyStroke] = {
        var table: [Character: KeyStroke] = [:]
        for letter in "abcdefghijklmnopqrstuvwxyz" {
            let upper = Character(letter.uppercased())
            table[letter] = KeyStroke(code: "Key\(upper)", needsShift: false)
            table[upper] = KeyStroke(code: "Key\(upper)", needsShift: true)
        }
        for (digit, symbol) in zip("1234567890", "!@#$%^&*()") {
            table[digit] = KeyStroke(code: "Digit\(digit)", needsShift: false)
            table[symbol] = KeyStroke(code: "Digit\(digit)", needsShift: true)
        }
        let punctuation: [(Character, Character, String)] = [
            ("-", "_", "Minus"), ("=", "+", "Equal"), ("[", "{", "BracketLeft"), ("]", "}", "BracketRight"),
            ("\\", "|", "Backslash"), (";", ":", "Semicolon"), ("'", "\"", "Quote"), ("`", "~", "Backquote"),
            (",", "<", "Comma"), (".", ">", "Period"), ("/", "?", "Slash")
        ]
        for (plain, shifted, code) in punctuation {
            table[plain] = KeyStroke(code: code, needsShift: false)
            table[shifted] = KeyStroke(code: code, needsShift: true)
        }
        table[" "] = KeyStroke(code: "Space", needsShift: false)
        return table
    }()

    /// USB HID keyboard page usage, as reported by a hardware keyboard.
    public static func code(hidUsage usage: Int) -> String? {
        switch usage {
        case 0x04...0x1D: "Key\(Character(UnicodeScalar(UInt8(usage - 0x04) + UInt8(ascii: "A"))))"
        case 0x1E...0x26: "Digit\(usage - 0x1D)"
        case 0x3A...0x45: "F\(usage - 0x39)"
        case 0x68...0x6F: "F\(usage - 0x68 + 13)"
        case 0x59...0x61: "Numpad\(usage - 0x58)"
        default: namedUsages[usage]
        }
    }

    private static let namedUsages: [Int: String] = [
        0x27: "Digit0", 0x28: "Enter", 0x29: "Escape", 0x2A: "Backspace", 0x2B: "Tab", 0x2C: "Space",
        0x2D: "Minus", 0x2E: "Equal", 0x2F: "BracketLeft", 0x30: "BracketRight", 0x31: "Backslash",
        0x33: "Semicolon", 0x34: "Quote", 0x35: "Backquote", 0x36: "Comma", 0x37: "Period", 0x38: "Slash",
        0x39: "CapsLock", 0x49: "Insert", 0x4A: "Home", 0x4B: "PageUp", 0x4C: "Delete", 0x4D: "End",
        0x4E: "PageDown", 0x4F: "ArrowRight", 0x50: "ArrowLeft", 0x51: "ArrowDown", 0x52: "ArrowUp",
        0x54: "NumpadDivide", 0x55: "NumpadMultiply", 0x56: "NumpadSubtract", 0x57: "NumpadAdd",
        0x58: "NumpadEnter", 0x62: "Numpad0", 0x63: "NumpadDecimal", 0x64: "IntlBackslash",
        0xE0: "ControlLeft", 0xE1: "ShiftLeft", 0xE2: "AltLeft", 0xE3: "MetaLeft",
        0xE4: "ControlRight", 0xE5: "ShiftRight", 0xE6: "AltRight", 0xE7: "MetaRight"
    ]
}
