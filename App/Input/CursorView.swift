import UIKit

/// The host sends the shape of its pointer but not a picture of it, so the app draws one.
final class CursorView: UIImageView {
    private struct Style {
        let symbol: String
        let size: CGFloat
        /// Which part of the image points at the target, 0...1.
        let hotSpot: CGPoint
        var rotation: CGFloat = 0
    }

    /// Drawn here: the system symbol carries a letter next to the beam.
    private static let beam = "beam"
    private static let middle = CGPoint(x: 0.5, y: 0.5)
    private var shape: String?
    private var style = Style(symbol: "cursorarrow", size: 12, hotSpot: CGPoint(x: 0.2, y: 0.08))

    init() {
        super.init(frame: .zero)
        contentMode = .center
        isUserInteractionEnabled = false
        show("default")
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show(_ name: String) {
        guard name != shape else { return }
        shape = name
        style = Self.style(for: name)
        image = Self.outlined(style)
        transform = .identity
        bounds.size = image?.size ?? .zero
        transform = CGAffineTransform(rotationAngle: style.rotation)
    }

    func setHotSpot(at location: CGPoint) {
        center = CGPoint(
            x: location.x + (0.5 - style.hotSpot.x) * bounds.width, y: location.y + (0.5 - style.hotSpot.y) * bounds.height
        )
    }

    /// Black with a white edge, so it stays visible on any background.
    private static func outlined(_ style: Style) -> UIImage? {
        let configuration = UIImage.SymbolConfiguration(pointSize: style.size, weight: .semibold)
        let picture = style.symbol == beam
            ? beamImage(height: style.size) : UIImage(systemName: style.symbol, withConfiguration: configuration)
        guard let symbol = picture else { return nil }
        let white = symbol.withTintColor(.white, renderingMode: .alwaysOriginal)
        let black = symbol.withTintColor(.black, renderingMode: .alwaysOriginal)
        let edge: CGFloat = 1
        let size = CGSize(width: symbol.size.width + edge * 2, height: symbol.size.height + edge * 2)
        return UIGraphicsImageRenderer(size: size).image { _ in
            for angle in stride(from: 0, to: 2 * CGFloat.pi, by: .pi / 8) {
                white.draw(at: CGPoint(x: edge + cos(angle) * edge, y: edge + sin(angle) * edge))
            }
            black.draw(at: CGPoint(x: edge, y: edge))
        }
    }

    private static func beamImage(height: CGFloat) -> UIImage {
        let size = CGSize(width: 5, height: height)
        return UIGraphicsImageRenderer(size: size).image { _ in
            let line: CGFloat = 1
            UIBezierPath(rect: CGRect(x: (size.width - line) / 2, y: 0, width: line, height: height)).fill()
            UIBezierPath(rect: CGRect(x: 0, y: 0, width: size.width, height: line)).fill()
            UIBezierPath(rect: CGRect(x: 0, y: height - line, width: size.width, height: line)).fill()
        }
    }

    private static func style(for name: String) -> Style {
        switch name {
        case "text": Style(symbol: beam, size: 11, hotSpot: middle)
        case "pointer": Style(symbol: "hand.point.up.left.fill", size: 12, hotSpot: CGPoint(x: 0.3, y: 0.05))
        case "ew-resize": Style(symbol: "arrow.left.and.right", size: 11, hotSpot: middle)
        case "ns-resize": Style(symbol: "arrow.up.and.down", size: 11, hotSpot: middle)
        case "nwse-resize": Style(symbol: "arrow.up.and.down", size: 11, hotSpot: middle, rotation: -.pi / 4)
        case "nesw-resize": Style(symbol: "arrow.up.and.down", size: 11, hotSpot: middle, rotation: .pi / 4)
        case "move": Style(symbol: "arrow.up.and.down.and.arrow.left.and.right", size: 11, hotSpot: middle)
        case "wait", "progress": Style(symbol: "hourglass", size: 11, hotSpot: middle)
        case "crosshair": Style(symbol: "plus", size: 12, hotSpot: middle)
        case "not-allowed": Style(symbol: "nosign", size: 11, hotSpot: middle)
        case "grab", "grabbing": Style(symbol: "hand.raised.fill", size: 11, hotSpot: middle)
        default: Style(symbol: "cursorarrow", size: 12, hotSpot: CGPoint(x: 0.2, y: 0.08))
        }
    }
}
