import Network
import Observation
import RemoteCore
import UIKit

/// Follows whether Tailscale is installed and on, and switches it.
///
/// iOS does not let one app switch another app's VPN. A shortcut the user makes once can, because Tailscale
/// offers a "Toggle" action; without it the best we can do is open the Tailscale app.
@MainActor
@Observable
final class TailscaleControl {
    enum State { case missing, off, on }

    static let shortcutName = "Xremote Tailscale"
    private static let app = URL(string: "tailscale://")!
    private static let store = URL(string: "https://apps.apple.com/app/id1470499037")!
    private static let newShortcut = URL(string: "shortcuts://create-shortcut")!

    private(set) var state = State.off
    /// Set once the shortcut has run successfully.
    private(set) var hasShortcut = UserDefaults.standard.bool(forKey: SettingKey.hasTailscaleShortcut)
    var isShowingHelp = false
    private(set) var shortcutFailed = false
    @ObservationIgnored private let monitor = NWPathMonitor()

    init() {
        refresh()
        // Turning a VPN on or off changes the network path.
        monitor.pathUpdateHandler = { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        monitor.start(queue: .main)
    }

    func refresh() {
        let new: State = TailnetInterface.isUp ? .on : UIApplication.shared.canOpenURL(Self.app) ? .off : .missing
        if new != state { state = new }
    }

    /// The switch: installs, runs the shortcut, or explains what to do.
    func toggle() {
        if state == .missing { install() } else if hasShortcut { runShortcut() } else { isShowingHelp = true }
    }

    func install() { UIApplication.shared.open(Self.store) }
    func openApp() { UIApplication.shared.open(Self.app) }
    func makeShortcut() { UIApplication.shared.open(Self.newShortcut) }

    func runShortcut() {
        shortcutFailed = false
        var url = URLComponents(string: "shortcuts://x-callback-url/run-shortcut")!
        url.queryItems = [
            URLQueryItem(name: "name", value: Self.shortcutName),
            URLQueryItem(name: "x-success", value: "xremote://shortcut-done"),
            URLQueryItem(name: "x-cancel", value: "xremote://shortcut-cancelled"),
            URLQueryItem(name: "x-error", value: "xremote://shortcut-failed")
        ]
        if let url = url.url { UIApplication.shared.open(url) }
    }

    /// The Shortcuts app reports back through our own address.
    func handle(_ url: URL) {
        switch url.host() {
        case "shortcut-done":
            remember(true)
            isShowingHelp = false
        case "shortcut-failed":
            remember(false)
            shortcutFailed = true
            isShowingHelp = true
        default: break
        }
        refresh()
    }

    private func remember(_ works: Bool) {
        hasShortcut = works
        UserDefaults.standard.set(works, forKey: SettingKey.hasTailscaleShortcut)
    }
}
