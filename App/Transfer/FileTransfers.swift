import Foundation
import Observation
import RemoteCore

/// Files going to and from the computer during one session, one at a time.
@MainActor
@Observable
final class FileTransfers {
    struct Item: Identifiable {
        enum Direction { case upload, download }
        enum State: Equatable { case waiting, running(Double), done(URL?), failed }
        let id = UUID()
        let name: String
        let direction: Direction
        var state = State.waiting

        var isFinished: Bool {
            switch state {
            case .waiting, .running: false
            case .done, .failed: true
            }
        }
    }

    private(set) var items: [Item] = []
    /// Files copied on the computer that can be fetched.
    private(set) var offered: [RemoteFile] = []
    @ObservationIgnored private let client: HostClient
    @ObservationIgnored private var queue: Task<Void, Never>?
    @ObservationIgnored private let folder = FileManager.default.temporaryDirectory.appending(path: "transfers-\(UUID().uuidString)")

    init(client: HostClient) { self.client = client }

    var active: Item? { items.first { !$0.isFinished } }

    func offer(_ files: [RemoteFile]) { offered = files }
    func dismissOffer() { offered = [] }

    func fetchOffered() {
        let files = offered
        offered = []
        for file in files {
            enqueue(Item(name: file.safeName, direction: .download)) { [client, folder] report in
                // A folder of its own keeps files with the same name apart.
                let own = folder.appending(path: UUID().uuidString)
                try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
                return try await client.download(file, to: own, progress: report)
            }
        }
    }

    /// `load` returns a readable file; `release` runs when it is no longer needed.
    func send(name: String, load: @escaping @Sendable () async throws -> URL, release: @escaping @Sendable (URL) -> Void) {
        enqueue(Item(name: name, direction: .upload)) { [client] report in
            let file = try await load()
            defer { release(file) }
            _ = try await client.upload(file, name: name, progress: report)
            return nil
        }
    }

    func clearFinished() { items.removeAll(where: \.isFinished) }

    /// Ends all transfers and deletes downloads that were not saved elsewhere.
    func cancel() {
        queue?.cancel()
        queue = nil
        items = []
        offered = []
        try? FileManager.default.removeItem(at: folder)
    }

    private func enqueue(_ item: Item, _ work: @escaping @Sendable (@escaping @Sendable (Double) -> Void) async throws -> URL?) {
        items.append(item)
        let previous = queue
        queue = Task { [weak self] in
            await withTaskCancellationHandler { await previous?.value } onCancel: { previous?.cancel() }
            guard !Task.isCancelled else { return }
            self?.set(item.id, .running(0))
            do {
                let result = try await work { fraction in
                    Task { @MainActor in self?.advance(item.id, to: fraction) }
                }
                self?.set(item.id, .done(result))
            } catch {
                AppLog.trace("transfer failed \(error)")
                self?.set(item.id, .failed)
            }
        }
    }

    private func advance(_ id: UUID, to fraction: Double) {
        guard let item = items.first(where: { $0.id == id }), case .running = item.state else { return }
        set(id, .running(fraction))
    }

    private func set(_ id: UUID, _ state: Item.State) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].state = state
    }
}
