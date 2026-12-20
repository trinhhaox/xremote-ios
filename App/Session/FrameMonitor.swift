import CoreGraphics
import Foundation
import LiveKitWebRTC

/// Sees every decoded frame, on WebRTC's thread, to report the first one and each change of size.
final class FrameMonitor: NSObject, LKRTCVideoRenderer, @unchecked Sendable {
    private let lock = NSLock()
    private var hasFrame = false
    private var size = CGSize.zero
    private let onFirstFrame: @MainActor () -> Void
    private let onSize: @MainActor (CGSize) -> Void

    init(onFirstFrame: @escaping @MainActor () -> Void, onSize: @escaping @MainActor (CGSize) -> Void) {
        self.onFirstFrame = onFirstFrame
        self.onSize = onSize
    }

    func setSize(_ size: CGSize) {}

    func renderFrame(_ frame: LKRTCVideoFrame?) {
        guard let frame else { return }
        let newSize = CGSize(width: Int(frame.width), height: Int(frame.height))
        let (isFirst, isResized) = lock.withLock {
            defer {
                hasFrame = true
                size = newSize
            }
            return (!hasFrame, size != newSize)
        }
        guard isFirst || isResized else { return }
        DispatchQueue.main.async { [onFirstFrame, onSize] in
            MainActor.assumeIsolated {
                if isResized { onSize(newSize) }
                if isFirst { onFirstFrame() }
            }
        }
    }
}
