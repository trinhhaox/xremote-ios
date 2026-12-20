import RemoteCore
import SwiftUI

struct AddHostView: View {
    let startsScanning: Bool
    let onAdd: (HostLink) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var problem: LocalizedStringKey?
    @State private var isScanning = false
    @State private var isHelpOpen = false
    @FocusState private var isTyping: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    scanCard
                    addressCard
                    helpCard
                }
                .frame(maxWidth: 520).frame(maxWidth: .infinity).padding()
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Thêm máy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Huỷ") { dismiss() } } }
            .sheet(isPresented: $isScanning) {
                QRScannerSheet { text in
                    isScanning = false
                    address = text
                    add()
                }
            }
        }
        .environment(\.scenesPaused, isScanning)
        .onAppear { if startsScanning { isScanning = true } }
        .sensoryFeedback(.error, trigger: problem != nil) { _, hasProblem in hasProblem }
    }

    private var scanCard: some View {
        VStack(spacing: 18) {
            QRScene().frame(height: 124)
            VStack(spacing: 4) {
                Text("Quét mã trên máy tính").font(.title3.weight(.semibold))
                Text("Mở Xremote trên máy tính để hiện mã QR.").font(.subheadline).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            Button { isScanning = true } label: { Label("Quét mã QR", systemImage: "qrcode.viewfinder") }.buttonStyle(.primary)
        }
        .cardStyle()
    }

    private var addressCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Hoặc nhập địa chỉ").font(.headline)
            HStack(spacing: 8) {
                TextField("may-tinh.ten-mang.ts.net", text: $address)
                    .focused($isTyping)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .submitLabel(.go)
                    .onSubmit(add)
                    .onChange(of: address) { problem = nil }
                if address.isEmpty {
                    PasteButton(payloadType: String.self) { values in
                        let text = values.first ?? ""
                        Task { @MainActor in address = text }
                    }
                    .labelStyle(.iconOnly).buttonBorderShape(.capsule)
                } else {
                    Button("Xoá", systemImage: "xmark.circle.fill") { address = "" }
                        .labelStyle(.iconOnly).foregroundStyle(.secondary).frame(width: 44, height: 44)
                }
            }
            .padding(.leading, 14).padding(.trailing, 6).frame(minHeight: 52)
            .background(Color(uiColor: .tertiarySystemGroupedBackground), in: .rect(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(problem != nil ? Color.red : isTyping ? .brand : .clear, lineWidth: 1.5)
            }
            if let problem { Label(problem, systemImage: "exclamationmark.circle.fill").font(.subheadline).foregroundStyle(.red) }
            if !address.trimmingCharacters(in: .whitespaces).isEmpty { Button("Kết nối", action: add).buttonStyle(.primary) }
        }
        .cardStyle()
        .animation(.smooth(duration: 0.25), value: address.isEmpty)
    }

    private var helpCard: some View {
        DisclosureGroup(isExpanded: $isHelpOpen) {
            VStack(alignment: .leading, spacing: 14) {
                help("network", "Ở bất kỳ đâu, qua Tailscale", "Cài Tailscale trên cả hai máy và đăng nhập cùng tài khoản, rồi chép địa chỉ trong Xremote trên máy tính.")
                help("wifi", "Cùng mạng Wi-Fi", "Bật kết nối trực tiếp trong Xremote trên máy tính, rồi quét mã QR.")
            }
            .padding(.top, 14)
        } label: {
            Text("Lấy địa chỉ ở đâu?").font(.headline).foregroundStyle(Color.primary)
        }
        .cardStyle()
    }

    private func help(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(Color.brand).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private func add() {
        do {
            onAdd(try HostLink(parsing: address))
        } catch HostLink.ParseError.insecurePublicHost {
            problem = "Địa chỉ http:// chỉ dùng được trong mạng nội bộ."
        } catch {
            problem = "Địa chỉ này không hợp lệ."
        }
    }
}
