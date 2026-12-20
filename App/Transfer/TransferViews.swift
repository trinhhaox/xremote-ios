import RemoteCore
import SwiftUI

/// Offers files copied on the computer, and shows the transfer in progress.
struct TransferBanner: View {
    @Environment(\.locale) private var locale
    let transfers: FileTransfers
    let onShowList: () -> Void

    var body: some View {
        if let first = transfers.offered.first {
            HStack(spacing: 12) {
                Image(systemName: "doc.on.clipboard").foregroundStyle(.tint)
                VStack(alignment: .leading) {
                    if transfers.offered.count == 1 {
                        Text(verbatim: first.safeName).lineLimit(1).truncationMode(.middle)
                    } else {
                        Text("\(transfers.offered.count) tệp vừa sao chép trên máy tính")
                    }
                    Text(size).font(.caption).foregroundStyle(.secondary)
                }
                Button("Tải về", action: transfers.fetchOffered).buttonStyle(.borderedProminent).foregroundStyle(.black)
                Button("Bỏ qua", systemImage: "xmark", action: transfers.dismissOffer).labelStyle(.iconOnly)
            }
            .bannerStyle()
        } else if let item = transfers.active {
            Button(action: onShowList) {
                HStack(spacing: 12) {
                    Image(systemName: item.direction == .upload ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                        .symbolRenderingMode(.hierarchical).font(.title3).foregroundStyle(Color.brand).symbolEffect(.pulse)
                    Text(verbatim: item.name).lineLimit(1).truncationMode(.middle)
                    if case let .running(fraction) = item.state { ProgressView(value: fraction).frame(width: 80) }
                }
            }
            .bannerStyle()
        }
    }

    private var size: String {
        transfers.offered.reduce(Int64(0)) { $0 + max(0, $1.size) }.formatted(.byteCount(style: .file).locale(locale))
    }
}

private extension View {
    func bannerStyle() -> some View {
        font(.subheadline).padding(.horizontal, 14).padding(.vertical, 8)
            .background(.ultraThinMaterial, in: .rect(cornerRadius: 16)).padding(.horizontal)
    }
}

private struct TransferIcon: View {
    let item: FileTransfers.Item

    var body: some View {
        Image(systemName: symbol).font(.title2).symbolRenderingMode(.hierarchical).foregroundStyle(color)
            .contentTransition(.symbolEffect(.replace)).symbolEffect(.pulse, isActive: isRunning)
            .frame(width: 32).accessibilityHidden(true)
    }

    private var isRunning: Bool { if case .running = item.state { true } else { false } }

    private var symbol: String {
        switch item.state {
        case .waiting: "clock.fill"
        case .running: item.direction == .upload ? "arrow.up.circle.fill" : "arrow.down.circle.fill"
        case .done: "checkmark.circle.fill"
        case .failed: "exclamationmark.circle.fill"
        }
    }

    private var color: Color {
        switch item.state {
        case .waiting: .secondary
        case .running, .done: .brand
        case .failed: .red
        }
    }
}

struct TransferListView: View {
    let transfers: FileTransfers
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(transfers.items) { item in
                HStack(spacing: 12) {
                    TransferIcon(item: item)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: item.name).lineLimit(1).truncationMode(.middle)
                        detail(of: item).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if case let .done(file?) = item.state {
                        ShareLink(item: file) { Label("Lưu hoặc chia sẻ", systemImage: "square.and.arrow.up").labelStyle(.iconOnly) }
                    }
                }
            }
            .overlay { if transfers.items.isEmpty { ContentUnavailableView("Chưa có tệp nào", systemImage: "tray", description: Text("Tệp gửi đi và tải về trong phiên này sẽ hiện ở đây.")) } }
            .navigationTitle("Tệp")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } }
                ToolbarItem(placement: .topBarLeading) {
                    Button("Xoá danh sách", action: transfers.clearFinished).disabled(!transfers.items.contains(where: \.isFinished))
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder private func detail(of item: FileTransfers.Item) -> some View {
        switch item.state {
        case .waiting: Text("Đang chờ")
        case let .running(fraction): ProgressView(value: fraction)
        case .done: item.direction == .upload ? Text("Đã lưu vào Tải về trên máy tính") : Text("Đã tải xong. Lưu lại trước khi ngắt kết nối.")
        case .failed: Text("Không chuyển được").foregroundStyle(.red)
        }
    }
}
