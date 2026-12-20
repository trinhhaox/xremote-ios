import AVFoundation
import LiveKitWebRTC
import UIKit

/// Shows decoded frames as soon as they arrive. The system layer also converts colours the way each frame asks for.
final class VideoLayerView: UIView {
    override static var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }

    let renderer: FrameRenderer

    init() {
        renderer = FrameRenderer()
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        guard let layer = layer as? AVSampleBufferDisplayLayer else { return }
        layer.videoGravity = .resize
        renderer.attach(to: layer.sampleBufferRenderer)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

/// Called on WebRTC's decoding thread; `AVSampleBufferVideoRenderer` accepts frames from any thread.
final class FrameRenderer: NSObject, LKRTCVideoRenderer, @unchecked Sendable {
    private let lock = NSLock()
    private var output: AVSampleBufferVideoRenderer?
    private var format: CMVideoFormatDescription?

    func attach(to output: AVSampleBufferVideoRenderer) { lock.withLock { self.output = output } }

    func clear() {
        lock.withLock {
            format = nil
            output?.flush(removingDisplayedImage: true)
        }
    }

    func setSize(_ size: CGSize) {}

    func renderFrame(_ frame: LKRTCVideoFrame?) {
        guard let image = (frame?.buffer as? LKRTCCVPixelBuffer)?.pixelBuffer else { return }
        lock.withLock {
            guard let output, let sample = sample(of: image) else { return }
            if output.status == .failed || output.requiresFlushToResumeDecoding { output.flush() }
            output.enqueue(sample)
        }
    }

    private func sample(of image: CVPixelBuffer) -> CMSampleBuffer? {
        if format.map({ !CMVideoFormatDescriptionMatchesImageBuffer($0, imageBuffer: image) }) ?? true {
            CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: image, formatDescriptionOut: &format)
        }
        guard let format else { return nil }
        var timing = CMSampleTimingInfo(
            duration: .invalid, presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()), decodeTimeStamp: .invalid
        )
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(
            allocator: nil, imageBuffer: image, formatDescription: format, sampleTiming: &timing, sampleBufferOut: &sample
        )
        guard let sample, let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true),
              CFArrayGetCount(attachments) > 0 else { return nil }
        let first = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
        CFDictionarySetValue(
            first, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
            Unmanaged.passUnretained(kCFBooleanTrue).toOpaque()
        )
        return sample
    }
}
