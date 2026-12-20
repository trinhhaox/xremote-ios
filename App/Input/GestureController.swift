import RemoteCore
import UIKit

/// Turns touches into pointer actions.
///
/// Both modes share: two-finger tap = right click, pinch = zoom, hold then drag = drag, hold then let go = right click.
/// A double tap on a text field shows the keyboard, and the next double tap hides it.
/// - trackpad: one finger moves the pointer, tap clicks where the pointer is, two fingers scroll,
///   or move the picture when `twoFingersMovePicture` is set because the virtual mouse has a wheel.
/// - touch: tap clicks under the finger, one finger scrolls, two fingers move the picture.
final class GestureController: NSObject, UIGestureRecognizerDelegate {
    private enum Hold { case none, armed, dragging }

    var mode: PointerMode = .trackpad
    var twoFingersMovePicture = false
    private unowned let screen: RemoteScreenView
    private let oneFinger = UIPanGestureRecognizer()
    private let twoFingers = UIPanGestureRecognizer()
    private let pinch = UIPinchGestureRecognizer()
    private let tap = UITapGestureRecognizer()
    private let twoFingerTap = UITapGestureRecognizer()
    private let hold = UILongPressGestureRecognizer()
    private let haptic = UIImpactFeedbackGenerator(style: .medium)
    private var holdState = Hold.none
    private var holdStart = CGPoint.zero
    private var holdLast = CGPoint.zero
    private var glide = CGPoint.zero
    private var lastStep: TimeInterval = 0
    private var lastTap: (time: TimeInterval, location: CGPoint)?

    init(screen: RemoteScreenView) {
        self.screen = screen
        super.init()
        oneFinger.maximumNumberOfTouches = 1
        twoFingers.minimumNumberOfTouches = 2
        twoFingers.maximumNumberOfTouches = 2
        twoFingerTap.numberOfTouchesRequired = 2
        hold.minimumPressDuration = 0.35
        hold.allowableMovement = 8
        oneFinger.addTarget(self, action: #selector(moved))
        twoFingers.addTarget(self, action: #selector(movedTwo))
        pinch.addTarget(self, action: #selector(pinched))
        tap.addTarget(self, action: #selector(tapped))
        twoFingerTap.addTarget(self, action: #selector(tappedTwo))
        hold.addTarget(self, action: #selector(held))
        for recognizer in [oneFinger, twoFingers, pinch, tap, twoFingerTap, hold] {
            recognizer.delegate = self
            // A mouse or trackpad is handled by PointerDeviceController.
            if recognizer !== pinch { recognizer.allowedTouchTypes = [UITouch.TouchType.direct, .pencil].map { $0.rawValue as NSNumber } }
            screen.addGestureRecognizer(recognizer)
        }
    }

    private var movesPicture: Bool { mode == .touch || twoFingersMovePicture }
    private var input: InputSender? { screen.session.input }

    // MARK: Moving and scrolling

    @objc private func moved(_ pan: UIPanGestureRecognizer) {
        let translation = pan.translation(in: screen)
        pan.setTranslation(.zero, in: screen)
        if pan.state == .began { begin() }
        switch mode {
        case .trackpad: screen.movePointer(by: accelerated(translation, velocity: pan.velocity(in: screen)))
        case .touch: scroll(pan, translation, anchorsPointer: true)
        }
    }

    @objc private func movedTwo(_ pan: UIPanGestureRecognizer) {
        let translation = pan.translation(in: screen)
        pan.setTranslation(.zero, in: screen)
        if pan.state == .began { begin() }
        if movesPicture {
            screen.panViewport(by: translation)
        } else {
            scroll(pan, translation, anchorsPointer: false)
        }
    }

    private func scroll(_ pan: UIPanGestureRecognizer, _ translation: CGPoint, anchorsPointer: Bool) {
        if pan.state == .began, anchorsPointer, let point = screen.viewport.screenPoint(at: pan.location(in: screen)) {
            screen.movePointer(to: point)
        }
        screen.scroll(by: translation)
        if pan.state == .ended {
            let velocity = pan.velocity(in: screen)
            if hypot(velocity.x, velocity.y) > 250 { glide = velocity }
        }
    }

    /// Slow movements stay precise, fast ones cross the screen.
    private func accelerated(_ translation: CGPoint, velocity: CGPoint) -> CGPoint {
        let boost = 1 + min(hypot(velocity.x, velocity.y) / 900, 1.6)
        return CGPoint(x: translation.x * boost, y: translation.y * boost)
    }

    /// Scrolling keeps going after the fingers lift, then slows down.
    func step(at time: TimeInterval) {
        let elapsed = min(time - lastStep, 0.05)
        lastStep = time
        guard glide != .zero else { return }
        screen.scroll(by: CGPoint(x: glide.x * elapsed, y: glide.y * elapsed))
        let decay = pow(0.04, elapsed)
        glide = CGPoint(x: glide.x * decay, y: glide.y * decay)
        if hypot(glide.x, glide.y) < 20 { glide = .zero }
    }

    func startGliding(_ velocity: CGPoint) { glide = velocity }

    @objc private func pinched(_ pinch: UIPinchGestureRecognizer) {
        if pinch.state == .began { begin() }
        screen.zoom(by: pinch.scale, around: pinch.location(in: screen))
        pinch.scale = 1
    }

    // MARK: Clicking and dragging

    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        let location = tap.location(in: screen)
        let isSecond = isSecondTap(at: location)
        begin()
        // The first tap already put the caret in place. Another click would select a word, which typing then replaces.
        if isSecond, screen.onDoubleTap?() == true { return }
        guard aim(at: location) else { return }
        input?.click(.left)
    }

    /// Timed here instead of with a double tap recognizer, which would hold back every single click.
    private func isSecondTap(at location: CGPoint) -> Bool {
        let now = CACurrentMediaTime()
        if let last = lastTap, now - last.time < 0.4, hypot(location.x - last.location.x, location.y - last.location.y) < 40 {
            lastTap = nil
            return true
        }
        lastTap = (now, location)
        return false
    }

    @objc private func tappedTwo(_ tap: UITapGestureRecognizer) {
        begin()
        guard aim(at: tap.location(in: screen)) else { return }
        input?.click(.right)
    }

    @objc private func held(_ press: UILongPressGestureRecognizer) {
        let location = press.location(in: screen)
        switch press.state {
        case .began:
            begin()
            guard aim(at: location) else { return }
            holdState = .armed
            holdStart = location
            holdLast = location
            haptic.impactOccurred()
        case .changed:
            if holdState == .armed, hypot(location.x - holdStart.x, location.y - holdStart.y) > 6 {
                holdState = .dragging
                input?.press(.left)
            }
            guard holdState == .dragging else { return }
            if mode == .trackpad {
                screen.movePointer(by: CGPoint(x: location.x - holdLast.x, y: location.y - holdLast.y))
            } else if let point = screen.viewport.screenPoint(at: location) {
                screen.movePointer(to: point)
            }
            holdLast = location
        case .ended:
            if holdState == .armed { input?.click(.right) }
            endHold()
        default:
            endHold()
        }
    }

    private func endHold() {
        input?.release(.left)
        holdState = .none
    }

    /// In touch mode moves the pointer under the finger; false when that is outside the picture.
    private func aim(at location: CGPoint) -> Bool {
        guard mode == .touch else { return true }
        guard let point = screen.viewport.screenPoint(at: location) else { return false }
        screen.movePointer(to: point)
        return true
    }

    private func begin() {
        glide = .zero
        screen.onInteraction?()
    }

    func gestureRecognizer(
        _ first: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith second: UIGestureRecognizer
    ) -> Bool {
        // Two fingers zoom and move the picture at once, as in Photos.
        movesPicture && Set([first, second]) == Set([pinch, twoFingers])
    }
}
