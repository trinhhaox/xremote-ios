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

/// Shaped like a mouse seen from above: two buttons with the wheel between them, and the palm rest below.
final class VirtualMouseView: UIView {
    /// Big enough to hit without looking; the palm rest carries no action, so it is safe to touch.
    static let size = CGSize(width: 104, height: 150)
    private static let buttonShare: CGFloat = 0.5
    private let body = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
    private let outline = CAShapeLayer()
    private let seams = CAShapeLayer()
    private let left: MouseKey
    private let right: MouseKey
    private let wheel: MouseWheel
    private let lock = MouseLock()
    /// The wheel answers touches this far beside its drawn edge, so a thumb that lands a little off still scrolls.
    private static let wheelSlack: CGFloat = 14
    /// Right after a scroll the thumb tends to come back less precisely, so the wheel claims a wider strip for a moment.
    private static let rescrollSlack: CGFloat = 24
    private static let rescrollWindow: TimeInterval = 0.6

    init(screen: ScreenHandle) {
        left = MouseKey(button: .left, label: String(localized: "Chuột trái", bundle: AppLanguageChoice.current.bundle), screen: screen, lock: lock)
        right = MouseKey(button: .right, label: String(localized: "Chuột phải", bundle: AppLanguageChoice.current.bundle), screen: screen, lock: lock)
        wheel = MouseWheel(screen: screen, lock: lock)
        super.init(frame: CGRect(origin: .zero, size: Self.size))
        body.backgroundColor = UIColor.black.withAlphaComponent(0.25)
        body.isUserInteractionEnabled = false
        addSubview(body)
        for key in [left, right, wheel] { addSubview(key) }
        seams.strokeColor = UIColor.white.withAlphaComponent(0.28).cgColor
        seams.lineWidth = 1.5
        seams.lineCap = .round
        seams.fillColor = nil
        outline.strokeColor = UIColor.white.withAlphaComponent(0.35).cgColor
        outline.lineWidth = 1.5
        outline.fillColor = nil
        layer.addSublayer(seams)
        layer.addSublayer(outline)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.35
        layer.shadowRadius = 10
        layer.shadowOffset = CGSize(width: 0, height: 4)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// A rounded body, slightly narrower at the front like a real mouse.
    private func shape(in rect: CGRect) -> UIBezierPath {
        let w = rect.width, h = rect.height, inset = w * 0.06
        let path = UIBezierPath()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + h * 0.42),
                      controlPoint1: CGPoint(x: rect.midX + w * 0.42 - inset, y: rect.minY),
                      controlPoint2: CGPoint(x: rect.maxX, y: rect.minY + h * 0.16))
        path.addCurve(to: CGPoint(x: rect.midX, y: rect.maxY),
                      controlPoint1: CGPoint(x: rect.maxX, y: rect.minY + h * 0.8),
                      controlPoint2: CGPoint(x: rect.midX + w * 0.4, y: rect.maxY))
        path.addCurve(to: CGPoint(x: rect.minX, y: rect.minY + h * 0.42),
                      controlPoint1: CGPoint(x: rect.midX - w * 0.4, y: rect.maxY),
                      controlPoint2: CGPoint(x: rect.minX, y: rect.minY + h * 0.8))
        path.addCurve(to: CGPoint(x: rect.midX, y: rect.minY),
                      controlPoint1: CGPoint(x: rect.minX, y: rect.minY + h * 0.16),
                      controlPoint2: CGPoint(x: rect.midX - w * 0.42 + inset, y: rect.minY))
        path.close()
        return path
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let path = shape(in: bounds)
        body.frame = bounds
        body.layer.mask = clip(path, offset: .zero)
        let split = bounds.height * Self.buttonShare
        left.frame = CGRect(x: 0, y: 0, width: bounds.midX, height: split)
        right.frame = CGRect(x: bounds.midX, y: 0, width: bounds.midX, height: split)
        // Each button is clipped to the body, so pressing lights up only inside the mouse.
        for key in [left, right] { key.layer.mask = clip(path, offset: key.frame.origin) }
        wheel.frame = CGRect(x: bounds.midX - MouseWheel.width / 2, y: 10, width: MouseWheel.width, height: split - 20)
        outline.path = path.cgPath
        layer.shadowPath = path.cgPath
        let lines = UIBezierPath()
        lines.move(to: CGPoint(x: bounds.midX, y: 4))
        lines.addLine(to: CGPoint(x: bounds.midX, y: split))
        lines.move(to: CGPoint(x: 2, y: split))
        lines.addLine(to: CGPoint(x: bounds.maxX - 2, y: split))
        seams.path = lines.cgPath
        seams.mask = clip(path, offset: .zero)
    }

    /// Gives touches near the wheel to the wheel, so scrolling never presses a button and moves the pointer.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha > 0.01, self.point(inside: point, with: event) else { return nil }
        let recent = ProcessInfo.processInfo.systemUptime - lock.wheelLiftedAt < Self.rescrollWindow
        let slack = recent ? Self.rescrollSlack : Self.wheelSlack
        if wheel.frame.insetBy(dx: -slack, dy: -8).contains(point) { return wheel }
        return super.hitTest(point, with: event)
    }

    private func clip(_ path: UIBezierPath, offset: CGPoint) -> CAShapeLayer {
        let layer = CAShapeLayer()
        layer.path = path.cgPath
        layer.frame = CGRect(origin: CGPoint(x: -offset.x, y: -offset.y), size: bounds.size)
        return layer
    }
}

/// Lets only one part of the mouse be used at a time, so a thumb resting on a button cannot disturb a scroll.
private final class MouseLock {
    weak var holder: UIView?
    var wheelLiftedAt: TimeInterval = 0
}

/// Follows one finger from touch to lift, also when it leaves the control.
private class MouseControl: UIView {
    let screen: ScreenHandle
    let lock: MouseLock
    let haptic = UIImpactFeedbackGenerator(style: .light)
    private var finger: UITouch?

    init(label: String, screen: ScreenHandle, lock: MouseLock) {
        self.screen = screen
        self.lock = lock
        super.init(frame: .zero)
        showFinger(false)
        isAccessibilityElement = true
        accessibilityLabel = label
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// How the control looks when no finger is on it.
    var restingAlpha: CGFloat { 0 }

    func began() {}
    func moved(by translation: CGPoint, at time: TimeInterval) {}
    func ended(at time: TimeInterval) {}

    func showFinger(_ isDown: Bool) { backgroundColor = UIColor.white.withAlphaComponent(isDown ? 0.3 : restingAlpha) }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard finger == nil, lock.holder == nil, let touch = touches.first else { return }
        finger = touch
        lock.holder = self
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
        if lock.holder === self { lock.holder = nil }
        showFinger(false)
        ended(at: time)
    }
}

private final class MouseKey: MouseControl {
    private let button: MouseButton
    private var travel = CGPoint.zero
    private var isDragging = false

    init(button: MouseButton, label: String, screen: ScreenHandle, lock: MouseLock) {
        self.button = button
        super.init(label: label, screen: screen, lock: lock)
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
    static let width: CGFloat = 40
    /// The wheel is short, so it turns further than the finger moves.
    private static let gain: CGFloat = 3
    private static let notch: CGFloat = 9
    override var restingAlpha: CGFloat { 0.16 }
    private let notches = CAReplicatorLayer()
    private let notchLine = CALayer()
    private var turn: CGFloat = 0
    private var velocity: CGFloat = 0
    private var lastMove: TimeInterval = 0

    init(screen: ScreenHandle, lock: MouseLock) {
        super.init(label: String(localized: "Con lăn", bundle: AppLanguageChoice.current.bundle), screen: screen, lock: lock)
        accessibilityTraits = .adjustable
        clipsToBounds = true
        layer.cornerRadius = Self.width / 2
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = UIColor.white.withAlphaComponent(0.3).cgColor
        showFinger(false)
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
        notchLine.frame = CGRect(x: 10, y: (shift < 0 ? shift + Self.notch : shift) - Self.notch / 2, width: max(0, bounds.width - 20), height: 2)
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
        lock.wheelLiftedAt = time
        guard time - lastMove < 0.08, abs(velocity) > 150 else { return }
        screen.view?.glide(CGPoint(x: 0, y: velocity * Self.gain))
    }

    override func accessibilityIncrement() { screen.view?.scroll(by: CGPoint(x: 0, y: 120)) }
    override func accessibilityDecrement() { screen.view?.scroll(by: CGPoint(x: 0, y: -120)) }
}
