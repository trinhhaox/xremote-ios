import RemoteCore
import SwiftUI
import UIKit

/// Lets controls outside the remote screen move its pointer and scroll.
@MainActor
final class ScreenHandle {
    weak var view: RemoteScreenView?
}

/// Mouse buttons and a wheel below the picture.
///
/// A button stays down as long as the finger does, so dragging works both with that finger and with another one
/// on the screen.
struct VirtualMouse: UIViewRepresentable {
    let screen: ScreenHandle

    func makeUIView(context: Context) -> VirtualMouseView { VirtualMouseView(screen: screen) }
    func updateUIView(_ view: VirtualMouseView, context: Context) {}
}

final class VirtualMouseView: UIView {
    /// Small enough to stay clear of gestures, with targets still above the 44 points Apple asks for.
    static let size = CGSize(width: 184, height: 52)

    init(screen: ScreenHandle) {
        super.init(frame: .zero)
        layer.cornerRadius = Self.size.height / 2
        layer.cornerCurve = .continuous
        clipsToBounds = true
        let left = MouseKey(button: .left, label: String(localized: "Chuột trái"), screen: screen)
        let right = MouseKey(button: .right, label: String(localized: "Chuột phải"), screen: screen)
        let wheel = MouseWheel(screen: screen)
        let row = UIStackView(arrangedSubviews: [left, wheel, right])
        row.spacing = 1
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor), row.bottomAnchor.constraint(equalTo: bottomAnchor),
            row.leadingAnchor.constraint(equalTo: leadingAnchor), row.trailingAnchor.constraint(equalTo: trailingAnchor),
            wheel.widthAnchor.constraint(equalToConstant: 46), left.widthAnchor.constraint(equalTo: right.widthAnchor)
        ])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

/// Follows one finger from touch to lift, also when it leaves the control.
private class MouseControl: UIView {
    let screen: ScreenHandle
    let haptic = UIImpactFeedbackGenerator(style: .light)
    private var finger: UITouch?

    init(label: String, screen: ScreenHandle) {
        self.screen = screen
        super.init(frame: .zero)
        showFinger(false)
        isAccessibilityElement = true
        accessibilityLabel = label
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func began() {}
    func moved(by translation: CGPoint, at time: TimeInterval) {}
    func ended(at time: TimeInterval) {}

    private func showFinger(_ isDown: Bool) { backgroundColor = UIColor.white.withAlphaComponent(isDown ? 0.36 : 0.14) }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard finger == nil, let touch = touches.first else { return }
        finger = touch
        showFinger(true)
        haptic.impactOccurred()
        screen.view?.onInteraction?()
        screen.view?.stopGliding()
        began()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let finger, touches.contains(finger) else { return }
        let now = finger.location(in: self), before = finger.previousLocation(in: self)
        moved(by: CGPoint(x: now.x - before.x, y: now.y - before.y), at: finger.timestamp)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let finger, touches.contains(finger) else { return }
        lift(at: finger.timestamp)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { touchesEnded(touches, with: event) }

    /// Hiding the mouse while a finger is down must not leave a button pressed on the computer.
    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil, let finger { lift(at: finger.timestamp) }
    }

    private func lift(at time: TimeInterval) {
        finger = nil
        showFinger(false)
        ended(at: time)
    }
}

private final class MouseKey: MouseControl {
    private let button: MouseButton
    private var travel = CGPoint.zero
    private var isDragging = false

    init(button: MouseButton, label: String, screen: ScreenHandle) {
        self.button = button
        super.init(label: label, screen: screen)
        accessibilityTraits = .button
    }

    override func began() {
        travel = .zero
        isDragging = false
        screen.view?.session.input?.press(button)
    }

    override func moved(by translation: CGPoint, at time: TimeInterval) {
        travel.x += translation.x
        travel.y += translation.y
        // A resting thumb always shifts a little; without this a click would become a tiny drag.
        if !isDragging, hypot(travel.x, travel.y) > 10 { isDragging = true }
        if isDragging { screen.view?.movePointer(by: translation) }
    }

    override func ended(at time: TimeInterval) { screen.view?.session.input?.release(button) }

    override func accessibilityActivate() -> Bool {
        screen.view?.session.input?.click(button)
        return true
    }
}

private final class MouseWheel: MouseControl {
    /// The wheel is short, so it turns further than the finger moves.
    private static let gain: CGFloat = 3
    private static let notch: CGFloat = 9
    private let notches = CAReplicatorLayer()
    private let notchLine = CALayer()
    private var turn: CGFloat = 0
    private var velocity: CGFloat = 0
    private var lastMove: TimeInterval = 0

    init(screen: ScreenHandle) {
        super.init(label: String(localized: "Con lăn"), screen: screen)
        accessibilityTraits = .adjustable
        clipsToBounds = true
        notchLine.backgroundColor = UIColor.white.withAlphaComponent(0.45).cgColor
        notchLine.cornerRadius = 1
        notches.addSublayer(notchLine)
        notches.instanceTransform = CATransform3DMakeTranslation(0, Self.notch, 0)
        layer.addSublayer(notches)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        notches.instanceCount = Int(bounds.height / Self.notch) + 2
        draw()
    }

    private func draw() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let shift = turn.truncatingRemainder(dividingBy: Self.notch)
        notchLine.frame = CGRect(x: 14, y: (shift < 0 ? shift + Self.notch : shift) - Self.notch / 2, width: max(0, bounds.width - 28), height: 2)
        CATransaction.commit()
    }

    override func began() {
        velocity = 0
        lastMove = 0
    }

    override func moved(by translation: CGPoint, at time: TimeInterval) {
        let before = (turn / Self.notch).rounded(.down)
        turn += translation.y
        if (turn / Self.notch).rounded(.down) != before { haptic.impactOccurred(intensity: 0.5) }
        draw()
        if lastMove > 0, time > lastMove { velocity = velocity * 0.6 + translation.y / (time - lastMove) * 0.4 }
        lastMove = time
        screen.view?.scroll(by: CGPoint(x: 0, y: translation.y * Self.gain))
    }

    override func ended(at time: TimeInterval) {
        guard time - lastMove < 0.08, abs(velocity) > 150 else { return }
        screen.view?.glide(CGPoint(x: 0, y: velocity * Self.gain))
    }

    override func accessibilityIncrement() { screen.view?.scroll(by: CGPoint(x: 0, y: 120)) }
    override func accessibilityDecrement() { screen.view?.scroll(by: CGPoint(x: 0, y: -120)) }
}
