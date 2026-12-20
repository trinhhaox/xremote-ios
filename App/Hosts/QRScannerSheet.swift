import AVFoundation
import SwiftUI

struct QRScannerSheet: View {
    let onCode: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var isAllowed: Bool?
    @State private var hasFound = false

    var body: some View {
        NavigationStack {
            Group {
                switch isAllowed {
                case true?: QRScannerView(onCode: found).ignoresSafeArea().overlay { ScanFrame() }
                case false?:
                    ContentUnavailableView {
                        Label("Chưa được dùng camera", systemImage: "camera.fill")
                    } description: {
                        Text("Cho phép Xremote dùng camera trong Cài đặt, hoặc quay lại và nhập địa chỉ.")
                    } actions: {
                        if let url = URL(string: UIApplication.openSettingsURLString) { Link("Mở Cài đặt", destination: url) }
                    }
                case nil: ProgressView()
                }
            }
            .navigationTitle("Quét mã QR")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Huỷ") { dismiss() } } }
        }
        .task { isAllowed = await AVCaptureDevice.requestAccess(for: .video) }
        .sensoryFeedback(.success, trigger: hasFound)
    }

    private func found(_ text: String) {
        hasFound = true
        onCode(text)
    }
}

/// Where to hold the code, over the camera picture.
private struct ScanFrame: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 28) {
            ScanCorners(length: 46, radius: 24)
                .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .frame(width: 240, height: 240)
                .phaseAnimator([false, true]) { frame, isSmall in
                    frame.scaleEffect(isSmall && !reduceMotion ? 0.95 : 1)
                } animation: { _ in .easeInOut(duration: 1.1) }
            Text("Đưa mã QR trên máy tính vào khung")
                .font(.subheadline.weight(.medium)).foregroundStyle(.white)
                .padding(.horizontal, 16).padding(.vertical, 10).background(.black.opacity(0.6), in: .capsule)
        }
        .allowsHitTesting(false)
    }
}

private struct QRScannerView: UIViewControllerRepresentable {
    let onCode: (String) -> Void
    func makeUIViewController(context: Context) -> ScannerController { ScannerController(onCode: onCode) }
    func updateUIViewController(_ controller: ScannerController, context: Context) {}
}

/// `startRunning` blocks, so the capture session is started and stopped on its own queue.
private final class CaptureRunner: @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "xremote.qr-scanner")
    func start() { queue.async { self.session.startRunning() } }
    func stop() { queue.async { self.session.stopRunning() } }
}

private final class ScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    private let runner = CaptureRunner()
    private var onCode: ((String) -> Void)?
    private var preview: AVCaptureVideoPreviewLayer?

    init(onCode: @escaping (String) -> Void) {
        self.onCode = onCode
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let output = AVCaptureMetadataOutput()
        guard let camera = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera),
              runner.session.canAddInput(input), runner.session.canAddOutput(output) else { return }
        runner.session.addInput(input)
        runner.session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]
        let layer = AVCaptureVideoPreviewLayer(session: runner.session)
        layer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(layer)
        preview = layer
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        runner.start()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        runner.stop()
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard let text = objects.lazy.compactMap({ ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }).first else { return }
        onCode?(text)
        onCode = nil
    }
}
