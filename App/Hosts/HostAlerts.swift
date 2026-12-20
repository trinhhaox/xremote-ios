import SwiftUI

/// The questions and answers the computer list can show.
struct HostAlerts: ViewModifier {
    @Binding var waitingForConsent: SavedHost?
    @Binding var wakeMessage: LocalizedStringKey?
    @Binding var renamed: SavedHost?
    @Binding var removed: SavedHost?
    @Binding var newName: String
    let onConsent: (SavedHost) -> Void
    let onRename: (SavedHost) -> Void
    let onRemove: (SavedHost) -> Void

    func body(content: Content) -> some View {
        content
            .alert("Mạng nội bộ không mã hoá mã truy cập", isPresented: isPresented($waitingForConsent), presenting: waitingForConsent) { host in
                Button("Tiếp tục") { onConsent(host) }
                Button("Huỷ", role: .cancel) {}
            } message: { _ in
                Text("Hình ảnh và điều khiển vẫn được mã hoá, nhưng người cùng mạng có thể đọc mã truy cập và chiếm phiên. Chỉ dùng trong mạng bạn tin cậy. Kết nối qua Tailscale không có rủi ro này.")
            }
            .alert("Đánh thức máy tính", isPresented: isPresented($wakeMessage), presenting: wakeMessage) { _ in
                Button("Xong") {}
            } message: { Text($0) }
            .alert("Đổi tên", isPresented: isPresented($renamed), presenting: renamed) { host in
                TextField("Tên máy", text: $newName)
                Button("Lưu") { onRename(host) }
                Button("Huỷ", role: .cancel) {}
            }
            .alert("Xoá máy này?", isPresented: isPresented($removed), presenting: removed) { host in
                Button("Xoá", role: .destructive) { onRemove(host) }
                Button("Huỷ", role: .cancel) {}
            } message: { Text("\($0.name) sẽ biến khỏi danh sách. Muốn dùng lại, bạn thêm máy từ đầu.") }
    }

    private func isPresented<T>(_ item: Binding<T?>) -> Binding<Bool> {
        Binding { item.wrappedValue != nil } set: { if !$0 { item.wrappedValue = nil } }
    }
}
