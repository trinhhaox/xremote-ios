import SwiftUI

/// A miniature remote screen with fingers showing one gesture. Colours are fixed because the screen is always dark.
struct GestureScene: View {
    let gesture: ScreenGesture

    var body: some View {
        LoopingScene(period: gesture == .keyboard ? 4.2 : 3.2, still: 0.5) { context, size, time in
            GesturePainter(context: context, size: size, time: time).paint(gesture)
        }
        .background(
            LinearGradient(colors: [Color(red: 0.16, green: 0.15, blue: 0.38), Color(red: 0.06, green: 0.06, blue: 0.16)], startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(.rect(cornerRadius: 14))
    }
}

private struct GesturePainter {
    let context: GraphicsContext
    let size: CGSize
    let time: Double
    private let accent = Color(red: 0.51, green: 0.55, blue: 0.97)

    func paint(_ gesture: ScreenGesture) {
        switch gesture {
        case .move: move()
        case .click: click(under: false)
        case .pointAndClick: click(under: true)
        case .rightClick: rightClick()
        case .drag: drag()
        case .zoom: zoom()
        case .movePicture: movePicture()
        case .scrollTwo: scroll(fingers: 2)
        case .scrollOne: scroll(fingers: 1)
        case .keyboard: keyboard()
        }
    }

    private func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * size.width, y: y * size.height) }
    private var window: CGRect { CGRect(x: size.width * 0.14, y: size.height * 0.14, width: size.width * 0.6, height: size.height * 0.62) }
    /// Fingers appear and leave with the loop, so its end does not jump.
    private var presence: Double { Motion.hold(time, 0.02, 0.98, ramp: 0.1) }

    private func drawWindow(_ rect: CGRect, scrolled: Double = 0, button: Double = 0, in context: GraphicsContext? = nil) {
        let context = context ?? self.context
        let unit = rect.height / 10
        context.fill(rect, radius: unit * 0.9, .white.opacity(0.13))
        for index in 0..<3 {
            let dot = CGRect(x: rect.minX + unit * (0.8 + 1.1 * Double(index)), y: rect.minY + unit * 0.75, width: unit * 0.7, height: unit * 0.7)
            context.fill(Path(ellipseIn: dot), with: .color(.white.opacity(0.4)))
        }
        var page = context
        page.clip(to: Path(CGRect(x: rect.minX, y: rect.minY + unit * 2.2, width: rect.width, height: unit * 7.4)))
        for index in 0..<9 {
            let width = rect.width * [0.8, 0.62, 0.72, 0.5, 0.78, 0.66, 0.4, 0.74, 0.58][index]
            let line = CGRect(x: rect.minX + unit, y: rect.minY + unit * (2.6 + 1.7 * Double(index) - scrolled * 6.8), width: width, height: unit * 0.8)
            if scrolled > 0 || index < 3 { page.fill(line, radius: unit * 0.4, .white.opacity(0.28)) }
        }
        if scrolled == 0 {
            let area = CGRect(x: rect.maxX - unit * 5.2, y: rect.maxY - unit * 2.4, width: unit * 4.2, height: unit * 1.6)
            page.fill(area, radius: unit * 0.5, .white.opacity(0.28))
            page.fill(area, radius: unit * 0.5, accent.opacity(button))
        }
    }

    private func move() {
        drawWindow(window)
        let slide = Motion.ease(time, 0.15, 0.48) - Motion.ease(time, 0.55, 0.88)
        context.pointer(at: Motion.mix(at(0.2, 0.22), at(0.58, 0.46), slide), height: 22)
        context.finger(at: Motion.mix(at(0.42, 0.62), at(0.8, 0.86), slide), press: 1, opacity: presence)
    }

    private func click(under: Bool) {
        let unit = window.height / 10
        let button = CGPoint(x: window.maxX - unit * 3.1, y: window.maxY - unit * 1.6)
        let press = Motion.hold(time, 0.35, 0.5)
        drawWindow(window, button: Motion.hold(time, 0.38, 0.85, ramp: 0.08))
        context.ripple(at: button, (time - 0.4) / 0.25, color: accent)
        if under {
            context.finger(at: Motion.mix(at(0.95, 0.95), button, Motion.ease(time, 0.08, 0.33)), press: press, opacity: presence)
        } else {
            context.pointer(at: button, height: 22)
            context.finger(at: at(0.87, 0.62), press: press, opacity: presence)
            context.ripple(at: at(0.87, 0.62), (time - 0.4) / 0.25)
        }
    }

    private func rightClick() {
        drawWindow(window)
        let tip = at(0.3, 0.36)
        let press = Motion.hold(time, 0.28, 0.42), open = Motion.hold(time, 0.36, 0.9, ramp: 0.07)
        var menu = context
        menu.opacity = open
        let rect = CGRect(x: tip.x + 8, y: tip.y + 6, width: size.width * 0.26, height: size.height * 0.42 * (0.7 + 0.3 * open))
        menu.fill(rect, radius: 6, Color(red: 0.22, green: 0.22, blue: 0.46))
        for index in 0..<3 {
            let line = CGRect(x: rect.minX + 8, y: rect.minY + rect.height * (0.17 + 0.29 * Double(index)), width: rect.width - (index == 1 ? 28 : 16), height: 5)
            menu.fill(line, radius: 2.5, index == 0 ? accent : .white.opacity(0.6))
        }
        context.pointer(at: tip, height: 22)
        for x in [0.78, 0.9] {
            context.finger(at: at(x, x == 0.78 ? 0.62 : 0.55), press: press, opacity: presence)
            context.ripple(at: at(x, x == 0.78 ? 0.62 : 0.55), (time - 0.32) / 0.25)
        }
    }

    private func drag() {
        let held = Motion.hold(time, 0.12, 0.85), slide = Motion.ease(time, 0.38, 0.68) * (1 - Motion.ease(time, 0.93, 1))
        let offset = CGPoint(x: size.width * 0.22 * slide, y: size.height * 0.16 * slide)
        let rect = CGRect(x: size.width * 0.1, y: size.height * 0.12, width: size.width * 0.46, height: size.height * 0.56).offsetBy(dx: offset.x, dy: offset.y)
        drawWindow(rect)
        context.outline(rect, radius: rect.height * 0.09, accent.opacity(Motion.hold(time, 0.3, 0.85)), width: 2)
        let finger = CGPoint(x: rect.midX + 10, y: rect.minY + rect.height * 0.42)
        context.finger(at: finger, press: held, opacity: presence)
        let wait = Motion.ease(time, 0.12, 0.32) * (1 - Motion.ease(time, 0.8, 0.86))
        var ring = Path()
        ring.addArc(center: finger, radius: 19, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * wait), clockwise: false)
        context.stroke(ring, with: .color(accent), style: StrokeStyle(lineWidth: 3, lineCap: .round))
    }

    private func zoom() {
        let open = Motion.ease(time, 0.12, 0.45) - Motion.ease(time, 0.55, 0.88)
        let center = at(0.5, 0.5), spread = size.height * (0.13 + 0.23 * open)
        var picture = context
        picture.translateBy(x: center.x, y: center.y)
        picture.scaleBy(x: 0.8 + 0.7 * open, y: 0.8 + 0.7 * open)
        picture.translateBy(x: -center.x, y: -center.y)
        drawWindow(CGRect(x: size.width * 0.2, y: size.height * 0.19, width: size.width * 0.6, height: size.height * 0.62), in: picture)
        context.finger(at: CGPoint(x: center.x + spread, y: center.y - spread * 0.6), press: 1, opacity: presence)
        context.finger(at: CGPoint(x: center.x - spread, y: center.y + spread * 0.6), press: 1, opacity: presence)
    }

    private func movePicture() {
        let slide = Motion.ease(time, 0.12, 0.45) - Motion.ease(time, 0.55, 0.88)
        let offset = CGPoint(x: size.width * (0.14 - 0.28 * slide), y: size.height * (0.08 - 0.16 * slide))
        drawWindow(CGRect(x: -size.width * 0.02, y: -size.height * 0.02, width: size.width * 1.04, height: size.height * 1.04).offsetBy(dx: offset.x, dy: offset.y))
        for shift in [-0.06, 0.06] {
            let point = at(0.5 + shift, 0.52 - shift * 0.6)
            context.finger(at: CGPoint(x: point.x + offset.x, y: point.y + offset.y), press: 1, opacity: presence)
        }
    }

    private func scroll(fingers: Int) {
        let slide = Motion.ease(time, 0.12, 0.45) - Motion.ease(time, 0.55, 0.88)
        drawWindow(window, scrolled: 0.001 + slide)
        for index in 0..<fingers {
            context.finger(at: at((fingers == 1 ? 0.62 : 0.8) + 0.11 * Double(index), 0.74 - 0.42 * slide - 0.05 * Double(index)), press: 1, opacity: presence)
        }
    }

    private func keyboard() {
        let shown = Motion.ease(time, 0.24, 0.36) - Motion.ease(time, 0.78, 0.9)
        let field = CGRect(x: size.width * 0.18, y: size.height * 0.16, width: size.width * 0.64, height: size.height * 0.2)
        context.fill(field, radius: 7, .white.opacity(0.14))
        context.outline(field, radius: 7, shown > 0.5 ? accent : .white.opacity(0.4), width: 2)
        let typed = Motion.ease(time, 0.42, 0.6) * (1 - Motion.ease(time, 0.94, 1))
        context.fill(CGRect(x: field.minX + 10, y: field.midY - 3, width: field.width * 0.5 * typed, height: 6), radius: 3, .white.opacity(0.75))
        let board = CGRect(x: 0, y: size.height * (1.02 - 0.5 * shown), width: size.width, height: size.height * 0.55)
        context.fill(board, radius: 10, Color(red: 0.19, green: 0.19, blue: 0.41))
        for row in 0..<3 {
            let keys = [9, 8, 6][row], gap = 4.0
            let width = (size.width - 20 - gap * 8) / 9, height = (board.height - 24) / 3 - gap
            let indent = (size.width - Double(keys) * (width + gap) + gap) / 2
            for key in 0..<keys {
                context.fill(CGRect(x: indent + Double(key) * (width + gap), y: board.minY + 8 + Double(row) * (height + gap), width: width, height: height), radius: 3, .white.opacity(0.3))
            }
        }
        let point = CGPoint(x: field.maxX - 24, y: field.midY)
        let taps = [0.12, 0.2, 0.66, 0.74]
        let press = taps.map { Motion.hold(time, $0, $0 + 0.05, ramp: 0.02) }.max() ?? 0
        for tap in taps { context.ripple(at: point, (time - tap) / 0.1) }
        context.finger(at: point, press: press, opacity: max(Motion.hold(time, 0.03, 0.34), Motion.hold(time, 0.58, 0.88)))
    }
}
