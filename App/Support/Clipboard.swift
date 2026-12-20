import UIKit
import UniformTypeIdentifiers

enum Clipboard {
    /// iOS may ask the user before this returns.
    static func read() -> String? { UIPasteboard.general.string }

    /// Local only: through Universal Clipboard the text would go straight back to a nearby Mac.
    static func write(_ text: String) {
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: text]], options: [.localOnly: true])
    }
}
