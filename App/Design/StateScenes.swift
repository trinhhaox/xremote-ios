import SwiftUI

/// The small computer on a card: lit with a moving pointer when it is ready.
struct ComputerScene: View {
    let platform: String?
    let isOn: Bool

    var body: some View {
        if isOn { picture(period: 5) } else { picture(period: 5).environment(\.scenesPaused, true).opacity(0.55) }
    }

    private func picture(period: Double) -> some View {
        LoopingScene(period: period, still: 0.3) { context, size, time in
            let isLaptop = platform == "macos"
            let screen = context.computer(
                in: CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1), isLaptop: isLaptop,
                frame: isOn ? .brand : .secondary, screen: isOn ? .brand.opacity(0.16) : .secondary.opacity(0.12)
            )
            guard isOn else { return }
            let window = CGRect(x: screen.minX, y: screen.minY, width: screen.width * 0.62, height: screen.height * 0.7)
            context.fill(window, radius: 3, .brand.opacity(0.35))
            let path = [CGPoint(x: 0.3, y: 0.35), CGPoint(x: 0.7, y: 0.5), CGPoint(x: 0.48, y: 0.15)]
                .map { CGPoint(x: screen.minX + $0.x * screen.width, y: screen.minY + $0.y * screen.height) }
            var tip = Motion.mix(path[0], path[1], Motion.ease(time, 0.1, 0.3))
            tip = Motion.mix(tip, path[2], Motion.ease(time, 0.42, 0.62))
            tip = Motion.mix(tip, path[0], Motion.ease(time, 0.75, 0.95))
            context.pointer(at: tip, height: size.height * 0.34)
        }
    }
}

/// This device and the computer, with what happens between them.
struct LinkScene: View {
    enum Style: Equatable {
        case flowing(Color)
        /// Nothing passes; the symbol says why.
        case stopped(String, Color)
    }

    let style: Style
    let platform: String?

    var body: some View {
        ZStack {
            scene
            if case let .stopped(symbol, color) = style {
                Image(systemName: symbol)
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(color)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 48, height: 48)
                    .background(Color(uiColor: .systemBackground), in: .circle)
                    .background(color.opacity(0.2), in: .circle.inset(by: -5))
                    .offset(x: platform == "macos" ? -24 : -30)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: 270, height: 120)
    }

    private var color: Color {
        switch style { case let .flowing(color), let .stopped(_, color): color }
    }

    private var scene: some View {
        LoopingScene(period: 1.8, still: 0.4) { context, size, time in
            let phone = CGRect(x: 2, y: 18, width: 46, height: 84)
            context.fill(phone, radius: 11, color.opacity(0.14))
            context.outline(phone.insetBy(dx: 1.5, dy: 1.5), radius: 10, color, width: 3)
            context.fill(CGRect(x: phone.midX - 7, y: phone.minY + 7, width: 14, height: 3.5), radius: 2, color)
            let computer = CGRect(x: size.width - 108, y: 20, width: 106, height: 80)
            let screen = context.computer(in: computer, isLaptop: platform == "macos", frame: color, screen: color.opacity(0.14))

            let from = phone.maxX + 14, to = computer.minX - (platform == "macos" ? 2 : 14), count = 6
            for index in 0..<count {
                let place = Double(index) / Double(count - 1)
                let distance = abs(time * 1.5 - 0.25 - place)
                let glow = isFlowing ? max(0, 1 - distance * 3) : 0
                let radius = 2.5 + 2 * glow
                let center = CGPoint(x: from + (to - from) * place, y: phone.midY)
                context.fill(
                    Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                    with: .color(color.opacity(0.25 + 0.75 * glow))
                )
            }
            if isFlowing {
                let arrived = Motion.hold(time, 0.72, 1, ramp: 0.1)
                context.fill(screen, radius: 4, color.opacity(0.12 + 0.3 * arrived))
            }
        }
    }

    private var isFlowing: Bool { if case .flowing = style { true } else { false } }
}

/// A QR code being read.
struct QRScene: View {
    private static let cells = ["1110111", "1010101", "1110111", "0101010", "1110110", "1010011", "1110101"]

    var body: some View {
        LoopingScene(period: 2.8, still: 0.25) { context, size, time in
            let side = min(size.width, size.height)
            let frame = CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side).insetBy(dx: 3, dy: 3)
            let sweep = 0.5 - 0.5 * cos(time * 2 * .pi)
            let code = frame.insetBy(dx: side * 0.17, dy: side * 0.17)
            let cell = code.width / 7
            let lineY = code.minY - 4 + (code.height + 8) * sweep
            for (row, text) in Self.cells.enumerated() {
                for (column, character) in text.enumerated() where character == "1" {
                    let rect = CGRect(x: code.minX + CGFloat(column) * cell, y: code.minY + CGFloat(row) * cell, width: cell, height: cell)
                    let lit = max(0, 1 - abs(rect.midY - lineY) / (cell * 1.8))
                    context.fill(rect.insetBy(dx: 1, dy: 1), radius: 2.5, .primary.opacity(0.35 + 0.1 * lit))
                    context.fill(rect.insetBy(dx: 1, dy: 1), radius: 2.5, .brand.opacity(lit))
                }
            }
            context.stroke(ScanCorners(length: side * 0.2, radius: side * 0.1).path(in: frame), with: .color(.brand), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            context.fill(CGRect(x: code.minX - 8, y: lineY - 1.5, width: code.width + 16, height: 3), radius: 1.5, .brand)
        }
    }
}

/// The four corners of a viewfinder.
struct ScanCorners: Shape {
    let length: CGFloat
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for turn in 0..<4 {
            var corner = Path()
            corner.move(to: CGPoint(x: 0, y: length))
            corner.addLine(to: CGPoint(x: 0, y: radius))
            corner.addQuadCurve(to: CGPoint(x: radius, y: 0), control: .zero)
            corner.addLine(to: CGPoint(x: length, y: 0))
            let origins = [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)]
            path.addPath(corner, transform: CGAffineTransform(translationX: origins[turn].x, y: origins[turn].y).rotated(by: .pi / 2 * CGFloat(turn)))
        }
        return path
    }
}
