import LiveKitWebRTC
import RemoteCore
import UIKit

/// Shows the remote display and the pointer, and drives the per-frame work of the input sender.
final class RemoteScreenView: UIView {
    let session: RemoteSession
    private(set) var viewport = Viewport()
    private(set) var pointer = ScreenPoint.center
    private let video = VideoLayerView()
    private let cursor = CursorView()
    private var shownTrack: LKRTCVideoTrack?
    private var displayLink: CADisplayLink?
    private var gestures: GestureController?
    private var pointerDevice: PointerDeviceController?
    private var heldHardwareKeys: [UIKeyboardHIDUsage: String] = [:]
    /// The last hardware key held down, and when to send it again: the computer does not repeat keys by itself.
    private var repeating: (code: String, next: TimeInterval)?
    /// Fraction of finger movement applied to the pointer in trackpad mode.
    var pointerSpeed = 1.4
    var onInteraction: (() -> Void)?
    /// Returns true when the double tap is used up and must not click.
    var onDoubleTap: (() -> Bool)?

    init(session: RemoteSession) {
        self.session = session
        super.init(frame: .zero)
        backgroundColor = .black
        clipsToBounds = true
        isMultipleTouchEnabled = true
        addSubview(video)
        addSubview(cursor)
        gestures = GestureController(screen: self)
        pointerDevice = PointerDeviceController(screen: self)
        isAccessibilityElement = true
        accessibilityTraits = .allowsDirectInteraction
        accessibilityLabel = String(localized: "Màn hình máy tính", bundle: AppLanguageChoice.current.bundle)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var mode: PointerMode {
        get { gestures?.mode ?? .trackpad }
        set { gestures?.mode = newValue }
    }

    var twoFingersMovePicture: Bool {
        get { gestures?.twoFingersMovePicture ?? false }
        set { gestures?.twoFingersMovePicture = newValue }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        displayLink?.invalidate()
        displayLink = nil
        guard window != nil else { return show(nil) }
        let link = CADisplayLink(target: WeakTarget(self), selector: #selector(WeakTarget.step(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if viewport.container != bounds.size {
            viewport.container = bounds.size
            viewport.clampOffset()
            // The keyboard takes half the view away; keep the place being typed into visible.
            viewport.reveal(pointer, margin: 48)
        }
        place()
    }

    func show(_ track: LKRTCVideoTrack?) {
        guard shownTrack !== track else { return }
        shownTrack?.remove(video.renderer)
        video.renderer.clear()
        shownTrack = track
        track?.add(video.renderer)
    }

    func update(videoSize: CGSize, shape: String, hidesCursor: Bool) {
        if viewport.video != videoSize {
            viewport.video = videoSize
            viewport.clampOffset()
        }
        cursor.show(shape)
        cursor.isHidden = hidesCursor || shape == "none" || videoSize == .zero
        place()
    }

    private func place() {
        // Without this the layer would animate towards every new position.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        video.frame = viewport.contentFrame
        CATransaction.commit()
        cursor.setHotSpot(at: viewport.location(of: pointer))
    }

    fileprivate func step(at time: TimeInterval) {
        session.input?.tick(now: time)
        gestures?.step(at: time)
        if let key = repeating, key.next <= time {
            session.input?.keyDown(key.code, isRepeat: true)
            repeating = (key.code, time + 0.045)
        }
    }

    // MARK: Used by the gestures and the virtual mouse

    func movePointer(to point: ScreenPoint) {
        pointer = point.clamped
        session.input?.move(to: pointer, now: CACurrentMediaTime())
        viewport.reveal(pointer, margin: 48)
        place()
    }

    func movePointer(by translation: CGPoint) {
        let scaled = CGPoint(x: translation.x * pointerSpeed, y: translation.y * pointerSpeed)
        movePointer(to: viewport.moving(pointer, by: scaled))
    }

    func scroll(by translation: CGPoint) {
        // Content follows the finger, so the wheel turns the other way.
        session.input?.scroll(deltaX: -translation.x, deltaY: -translation.y, now: CACurrentMediaTime())
    }

    func glide(_ velocity: CGPoint) { gestures?.startGliding(velocity) }
    func stopGliding() { gestures?.startGliding(.zero) }

    func zoom(by factor: CGFloat, around anchor: CGPoint) {
        viewport.scale(by: factor, around: anchor)
        place()
    }

    func panViewport(by translation: CGPoint) {
        viewport.pan(by: translation)
        place()
    }

    // MARK: Mouse and trackpad

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        if let touch = touches.first(where: { $0.type == .indirectPointer }) { pointerDevice?.began(touch, with: event) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        if let touch = touches.first(where: { $0.type == .indirectPointer }) { pointerDevice?.moved(touch) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        if touches.contains(where: { $0.type == .indirectPointer }) { pointerDevice?.ended() }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        if touches.contains(where: { $0.type == .indirectPointer }) { pointerDevice?.ended() }
    }

    // MARK: Hardware keyboard

    /// Takes hardware key presses whenever nothing else on screen needs them.
    var wantsKeys = false {
        didSet {
            guard wantsKeys != oldValue else { return }
            repeating = nil
            if wantsKeys { becomeFirstResponder() }
        }
    }

    override var canBecomeFirstResponder: Bool { true }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let others = presses.filter { press in
            guard let key = press.key, let code = KeyCode.code(hidUsage: key.keyCode.rawValue) else { return true }
            heldHardwareKeys[key.keyCode] = code
            session.input?.keyDown(code)
            if !KeyCode.isModifier(code) { repeating = (code, CACurrentMediaTime() + 0.45) }
            return false
        }
        if !others.isEmpty { super.pressesBegan(others, with: event) }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let others = presses.filter { press in
            guard let key = press.key, let code = heldHardwareKeys.removeValue(forKey: key.keyCode) else { return true }
            session.input?.keyUp(code)
            if repeating?.code == code { repeating = nil }
            return false
        }
        if !others.isEmpty { super.pressesEnded(others, with: event) }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        pressesEnded(presses, with: event)
    }
}

/// `CADisplayLink` keeps its target alive; this one lets the view go.
private final class WeakTarget: NSObject {
    private weak var view: RemoteScreenView?
    init(_ view: RemoteScreenView) { self.view = view }
    @MainActor @objc func step(_ link: CADisplayLink) { view?.step(at: CACurrentMediaTime()) }
}
