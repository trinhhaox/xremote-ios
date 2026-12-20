import Observation
import RemoteCore
import SwiftUI

/// Knows which saved computers answer right now, and wakes the ones that do not.
@MainActor
@Observable
final class HostMonitor {
    enum Presence { case checking, ready, missing }

    private(set) var presence: [UUID: Presence] = [:]

    func presence(of host: SavedHost) -> Presence { presence[host.id] ?? .checking }

    /// Asks every computer again each ten seconds, until the task is cancelled.
    func watch(_ store: HostStore) async {
        while !Task.isCancelled {
            await check(store)
            try? await Task.sleep(for: .seconds(10))
        }
    }

    func check(_ store: HostStore) async {
        let hosts = store.hosts
        await withTaskGroup(of: (UUID, Bool, [WakeTarget]?).self) { group in
            for host in hosts {
                group.addTask {
                    do {
                        let device = try await HostClient(address: host.address).device(timeout: 4)
                        return (host.id, true, device.lan)
                    } catch {
                        // Asking for a code still means the computer is on.
                        return (host.id, error as? HostError == .authRequired, nil)
                    }
                }
            }
            for await (id, isOn, lan) in group where !Task.isCancelled {
                presence[id] = isOn ? .ready : .missing
                if let lan, lan != hosts.first(where: { $0.id == id })?.lan { store.update(id) { $0.lan = lan } }
            }
        }
    }

    /// Only another computer on the same network can send the wake-up packet, so every available one is asked.
    func wake(_ host: SavedHost, store: HostStore) async -> LocalizedStringKey {
        let helpers = store.hosts.filter { $0.id != host.id && presence[$0.id] == .ready && $0.address.mode == .tailscale }
        guard !helpers.isEmpty else {
            return "Cần một máy khác đang bật Xremote, cùng mạng với máy này và kết nối qua Tailscale."
        }
        var sent = false
        for helper in helpers {
            let client = HostClient(address: helper.address)
            for target in host.lan ?? [] where (try? await client.wake(target)) != nil { sent = true }
        }
        return sent ? "Đã gửi tín hiệu. Máy có thể mất khoảng một phút để sẵn sàng." : "Không gửi được tín hiệu đánh thức."
    }
}
