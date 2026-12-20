import CoreTransferable
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// A photo or video copied out of the library, so it can be read while it is being sent.
struct PickedFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .item) { received in
            let folder = FileManager.default.temporaryDirectory.appending(path: "picked-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let copy = folder.appending(path: received.file.lastPathComponent)
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PickedFile(url: copy)
        }
    }
}

enum PickError: Error { case unreadable }

extension FileTransfers {
    func send(files: [URL]) {
        for url in files {
            let isScoped = url.startAccessingSecurityScopedResource()
            send(name: url.lastPathComponent) {
                url
            } release: { file in
                if isScoped { file.stopAccessingSecurityScopedResource() }
            }
        }
    }

    func send(photos: [PhotosPickerItem]) {
        let stamp = Date.now.formatted(.verbatim(
            "\(year: .defaultDigits)\(month: .twoDigits)\(day: .twoDigits)-\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)\(second: .twoDigits)",
            timeZone: .current, calendar: .init(identifier: .gregorian)
        ))
        for (index, photo) in photos.enumerated() {
            let type = photo.supportedContentTypes.first { $0.preferredFilenameExtension != nil }
            let suffix = type?.preferredFilenameExtension ?? "jpg"
            send(name: "iPhone-\(stamp)-\(index + 1).\(suffix)") {
                guard let picked = try await photo.loadTransferable(type: PickedFile.self) else { throw PickError.unreadable }
                return picked.url
            } release: { file in
                try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
            }
        }
    }
}
