import CoreGraphics

/// Where the video sits inside the view, and how it is zoomed. Pure geometry, so it can be tested without a screen.
public struct Viewport: Equatable, Sendable {
    public static let zoomRange: ClosedRange<CGFloat> = 1...6

    public var container: CGSize
    public var video: CGSize
    public private(set) var zoom: CGFloat = 1
    public private(set) var offset: CGPoint = .zero

    public init(container: CGSize = .zero, video: CGSize = .zero) {
        self.container = container
        self.video = video
    }

    /// Video frame in view coordinates.
    public var contentFrame: CGRect {
        let size = scaledSize
        return CGRect(
            x: (container.width - size.width) / 2 + offset.x, y: (container.height - size.height) / 2 + offset.y,
            width: size.width, height: size.height
        )
    }

    private var scaledSize: CGSize {
        guard video.width > 0, video.height > 0 else { return .zero }
        let fit = min(container.width / video.width, container.height / video.height) * zoom
        return CGSize(width: video.width * fit, height: video.height * fit)
    }

    /// Nil in the black bars around the video.
    public func screenPoint(at location: CGPoint) -> ScreenPoint? {
        let frame = contentFrame
        guard frame.width > 0, frame.height > 0, frame.contains(location) else { return nil }
        return ScreenPoint(x: (location.x - frame.minX) / frame.width, y: (location.y - frame.minY) / frame.height).clamped
    }

    public func location(of point: ScreenPoint) -> CGPoint {
        let frame = contentFrame
        return CGPoint(x: frame.minX + point.x * frame.width, y: frame.minY + point.y * frame.height)
    }

    public func moving(_ point: ScreenPoint, by translation: CGPoint) -> ScreenPoint {
        let size = contentFrame.size
        guard size.width > 0, size.height > 0 else { return point }
        return ScreenPoint(x: point.x + translation.x / size.width, y: point.y + translation.y / size.height).clamped
    }

    /// Scales around `anchor`, so what is under the fingers stays there.
    public mutating func scale(by factor: CGFloat, around anchor: CGPoint) {
        guard factor.isFinite, factor > 0 else { return }
        let before = contentFrame
        let newZoom = min(max(zoom * factor, Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
        let ratio = newZoom / zoom
        zoom = newZoom
        offset.x += (before.midX - anchor.x) * (ratio - 1)
        offset.y += (before.midY - anchor.y) * (ratio - 1)
        clampOffset()
    }

    public mutating func pan(by translation: CGPoint) {
        offset.x += translation.x
        offset.y += translation.y
        clampOffset()
    }

    /// Pans just enough to keep `point` at least `margin` inside the view, on the sides where the picture is cut off.
    public mutating func reveal(_ point: ScreenPoint, margin: CGFloat) {
        let target = location(of: point)
        let size = scaledSize
        var shift = CGPoint.zero
        if target.x < margin { shift.x = margin - target.x }
        if target.x > container.width - margin { shift.x = container.width - margin - target.x }
        if target.y < margin { shift.y = margin - target.y }
        if target.y > container.height - margin { shift.y = container.height - margin - target.y }
        if size.width <= container.width { shift.x = 0 }
        if size.height <= container.height { shift.y = 0 }
        pan(by: shift)
    }

    /// A picture larger than the view covers it; a smaller one can be moved around but stays fully visible.
    public mutating func clampOffset() {
        let size = scaledSize
        let limitX = abs(size.width - container.width) / 2
        let limitY = abs(size.height - container.height) / 2
        offset.x = min(max(offset.x, -limitX), limitX)
        offset.y = min(max(offset.y, -limitY), limitY)
    }
}
