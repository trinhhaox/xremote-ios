import SwiftUI

extension EnvironmentValues {
    /// Set while something covers the scenes, so they do not draw for nothing.
    @Entry var scenesPaused = false
}

/// A drawing that repeats every `period` seconds. With Reduce Motion it stays at the moment `still` (0...1).
struct LoopingScene: View {
    let period: Double
    let still: Double
    let draw: (GraphicsContext, CGSize, Double) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenesPaused) private var isPaused
    @State private var start = Date.now

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion || isPaused)) { timeline in
            let elapsed = max(0, timeline.date.timeIntervalSince(start))
            let progress = reduceMotion ? still : (elapsed / period).truncatingRemainder(dividingBy: 1)
            Canvas { context, size in draw(context, size, progress) }
        }
        .accessibilityHidden(true)
    }
}

enum Motion {
    /// 0 before `start`, 1 after `end`, eased in between.
    static func ease(_ progress: Double, _ start: Double, _ end: Double) -> Double {
        let x = min(max((progress - start) / (end - start), 0), 1)
        return x * x * (3 - 2 * x)
    }

    /// Rises over `start..<start + ramp`, stays, then falls over the last `ramp` before `end`.
    static func hold(_ progress: Double, _ start: Double, _ end: Double, ramp: Double = 0.05) -> Double {
        ease(progress, start, start + ramp) * (1 - ease(progress, end - ramp, end))
    }

    static func mix(_ a: CGPoint, _ b: CGPoint, _ amount: Double) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * amount, y: a.y + (b.y - a.y) * amount)
    }
}

/// Shapes shared by the illustrations.
extension GraphicsContext {
    func fill(_ rect: CGRect, radius: CGFloat, _ color: Color) {
        fill(Path(roundedRect: rect, cornerRadius: radius, style: .continuous), with: .color(color))
    }

    func outline(_ rect: CGRect, radius: CGFloat, _ color: Color, width: CGFloat) {
        stroke(Path(roundedRect: rect, cornerRadius: radius, style: .continuous), with: .color(color), lineWidth: width)
    }

    func pointer(at tip: CGPoint, height: CGFloat) {
        var path = Path()
        path.move(to: tip)
        for (x, y) in [(0.0, 0.86), (0.22, 0.67), (0.37, 1.0), (0.52, 0.93), (0.38, 0.61), (0.66, 0.59)] {
            path.addLine(to: CGPoint(x: tip.x + x * height, y: tip.y + y * height))
        }
        path.closeSubpath()
        stroke(path, with: .color(.black.opacity(0.55)), style: StrokeStyle(lineWidth: height * 0.13, lineJoin: .round))
        fill(path, with: .color(.white))
    }

    /// A fingertip: `press` 0 hovers, 1 touches.
    func finger(at point: CGPoint, press: Double, opacity: Double = 1) {
        guard opacity > 0 else { return }
        let radius = 13 - 2.5 * press
        let circle = Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
        fill(circle, with: .color(.white.opacity((0.16 + 0.5 * press) * opacity)))
        stroke(circle, with: .color(.white.opacity(0.85 * opacity)), lineWidth: 1.5)
    }

    func ripple(at point: CGPoint, _ progress: Double, color: Color = .white) {
        guard progress > 0, progress < 1 else { return }
        let radius = 6 + 22 * progress
        stroke(
            Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)),
            with: .color(color.opacity(0.8 * (1 - progress))), lineWidth: 2
        )
    }

    /// A laptop or a desktop screen; returns the area inside the frame.
    @discardableResult
    func computer(in rect: CGRect, isLaptop: Bool, frame: Color, screen: Color) -> CGRect {
        let display = CGRect(
            x: rect.minX + (isLaptop ? rect.width * 0.1 : 0), y: rect.minY,
            width: rect.width * (isLaptop ? 0.8 : 1), height: rect.height * (isLaptop ? 0.86 : 0.78)
        )
        let line = max(2, rect.width * 0.028)
        if isLaptop {
            let base = CGRect(x: rect.minX, y: display.maxY + line * 0.4, width: rect.width, height: rect.height * 0.09)
            fill(base, radius: base.height / 2, frame)
        } else {
            let stand = CGRect(x: rect.midX - rect.width * 0.06, y: display.maxY, width: rect.width * 0.12, height: rect.height * 0.15)
            fill(Path(stand), with: .color(frame))
            fill(CGRect(x: rect.midX - rect.width * 0.2, y: rect.maxY - line * 1.2, width: rect.width * 0.4, height: line * 1.2), radius: line * 0.6, frame)
        }
        fill(display, radius: rect.width * 0.06, screen)
        outline(display.insetBy(dx: line / 2, dy: line / 2), radius: rect.width * 0.05, frame, width: line)
        return display.insetBy(dx: line * 1.8, dy: line * 1.8)
    }
}
