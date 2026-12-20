import Foundation
import Observation
import RemoteCore

struct SavedHost: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var hasCustomName = false
    var address: HostAddress
    var platform: String?
    /// Network cards, remembered while the computer is on so another one can wake it.
    var lan: [WakeTarget]?
    var lastDisplayID: String?
    var lastConnected: Date?
}

/// Saved computers. Access codes live in the Keychain, never in this list.
@MainActor
@Observable
final class HostStore {
    private static let listKey = "hosts.list"
    private static let clientKey = "client.id"
    private(set) var hosts: [SavedHost]
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hosts = defaults.data(forKey: Self.listKey).flatMap { try? JSONDecoder().decode([SavedHost].self, from: $0) } ?? []
    }

    /// Identifies this installation, so reconnecting does not look like a second viewer.
    var clientID: String {
        if let id = defaults.string(forKey: Self.clientKey) { return id }
        let id = "ios-\(UUID().uuidString.lowercased())"
        defaults.set(id, forKey: Self.clientKey)
        return id
    }

    /// Adds the host, or returns the one already saved at this address.
    func add(_ link: HostLink, name: String? = nil) -> SavedHost {
        if let token = link.token { save(token: token, for: link.address) }
        if let known = hosts.first(where: { $0.address == link.address }) { return known }
        let fallback = link.address.host.split(separator: ".").first.map(String.init) ?? link.address.host
        let host = SavedHost(
            name: name ?? (link.address.mode == .tailscale ? fallback : link.address.host), address: link.address
        )
        hosts.append(host)
        persist()
        return host
    }

    func update(_ id: UUID, _ change: (inout SavedHost) -> Void) {
        guard let index = hosts.firstIndex(where: { $0.id == id }) else { return }
        change(&hosts[index])
        persist()
    }

    func remove(_ host: SavedHost) {
        hosts.removeAll { $0.id == host.id }
        Keychain.set(nil, account: host.address.origin)
        persist()
    }

    func token(for address: HostAddress) -> String? { Keychain.get(account: address.origin) }
    func save(token: String, for address: HostAddress) { Keychain.set(token, account: address.origin) }

    private func persist() {
        if let data = try? JSONEncoder().encode(hosts) { defaults.set(data, forKey: Self.listKey) }
    }
}
