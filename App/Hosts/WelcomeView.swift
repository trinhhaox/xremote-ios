import SwiftUI

/// Shown until the first computer is added: what to do, in three steps.
struct WelcomeView: View {
    let onScan: () -> Void
    let onType: () -> Void

    var body: some View {
        VStack(spacing: 28) {
            LinkScene(style: .flowing(.brand), platform: "macos").padding(.top, 12)
            VStack(spacing: 8) {
                Text("Điều khiển máy tính từ xa").font(.title.bold())
                Text("Xem màn hình, dùng chuột và bàn phím máy tính ngay trên thiết bị này.").foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 18) {
                step("desktopcomputer", "Mở Xremote trên máy tính", "Cho phép Ghi màn hình và Trợ năng khi được hỏi.")
                step("qrcode.viewfinder", "Quét mã QR", "Mã hiện trong ứng dụng Xremote trên máy tính.")
                step("cursorarrow.rays", "Bấm Kết nối", "Những lần sau chỉ cần một lần bấm.")
            }
            .cardStyle()
            VStack(spacing: 10) {
                Button(action: onScan) { Label("Quét mã QR", systemImage: "qrcode.viewfinder") }.buttonStyle(.primary)
                Button("Nhập địa chỉ", action: onType).buttonStyle(.secondary)
            }
        }
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity)
    }

    private func step(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.title3.weight(.semibold)).foregroundStyle(Color.brand)
                .frame(width: 42, height: 42).background(Color.brand.opacity(0.14), in: .rect(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
