import Foundation

/// The interface language picked in Settings. `system` follows the language iOS gives the app.
enum AppLanguageChoice: String, CaseIterable, Identifiable {
    case system, vi, en
    var id: Self { self }

    static var current: AppLanguageChoice {
        UserDefaults.standard.string(forKey: SettingKey.language).flatMap(AppLanguageChoice.init(rawValue:)) ?? .system
    }

    /// The locale SwiftUI views resolve their text with; nil keeps the system's.
    var locale: Locale? { self == .system ? nil : Locale(identifier: rawValue) }

    /// The bundle `String(localized:bundle:)` reads, so text built outside SwiftUI follows the choice too.
    var bundle: Bundle {
        guard self != .system, let path = Bundle.main.path(forResource: rawValue, ofType: "lproj"), let bundle = Bundle(path: path) else { return .main }
        return bundle
    }
}
