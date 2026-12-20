import Foundation

public enum TextChunks {
    public static let maximumLength = 1024

    /// Pieces of at most 1,024 UTF-16 units that never cut a character in two.
    public static func split(_ text: String, limit: Int = maximumLength) -> [String] {
        var chunks: [String] = []
        var current = ""
        var length = 0
        for character in text {
            let size = character.utf16.count
            if length + size > limit, !current.isEmpty {
                chunks.append(current)
                current = ""
                length = 0
            }
            current.append(character)
            length += size
        }
        return current.isEmpty ? chunks : chunks + [current]
    }
}

/// What changed in the hidden text field: erase this many characters, then type the rest.
public struct TextEdit: Equatable, Sendable {
    public let deleteCount: Int
    public let insertion: String

    public init(from old: String, to new: String) {
        let common = zip(old, new).prefix { $0 == $1 }.count
        deleteCount = old.count - common
        insertion = String(new.dropFirst(common))
    }
}

/// Linux hosts ignore text messages, so plain characters become key strokes and everything else is pasted.
public enum LinuxTextStep: Equatable, Sendable {
    case keys([KeyStroke])
    case paste(String)

    public static func plan(_ text: String) -> [LinuxTextStep] {
        var steps: [LinuxTextStep] = []
        for character in text {
            switch (KeyCode.stroke(for: character), steps.last) {
            case let (stroke?, .keys(previous)): steps[steps.count - 1] = .keys(previous + [stroke])
            case let (stroke?, _): steps.append(.keys([stroke]))
            case let (nil, .paste(previous)): steps[steps.count - 1] = .paste(previous + String(character))
            case (nil, _): steps.append(.paste(String(character)))
            }
        }
        return steps
    }
}
