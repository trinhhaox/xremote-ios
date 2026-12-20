import RemoteCore
import UIKit

/// Mouse or trackpad attached to an iPad or iPhone: the remote pointer follows it exactly.
final class PointerDeviceController: NSObject, UIGestureRecognizerDelegate, UIPointerInteractionDelegate {
    private unowned let screen: RemoteScreenView
    private let wheel = UIPanGestureRecognizer()
    private var held: MouseButton?

    init(screen: RemoteScreenView) {
        self.screen = screen
        super.init()
        let hover = UIHoverGestureRecognizer(target: self, action: #selector(hovered))
        hover.delegate = self
        screen.addGestureRecognizer(hover)
        wheel.addTarget(self, action: #selector(scrolled))
        wheel.allowedScrollTypesMask = .all
        wheel.allowedTouchTypes = []
        screen.addGestureRecognizer(wheel)
        screen.addInteraction(UIPointerInteraction(delegate: self))
    }

    @objc private func hovered(_ hover: UIHoverGestureRecognizer) {
        guard hover.state == .began || hover.state == .changed else { return }
        aim(at: hover.location(in: screen))
    }

    @objc private func scrolled(_ pan: UIPanGestureRecognizer) {
        screen.scroll(by: pan.translation(in: screen))
        pan.setTranslation(.zero, in: screen)
    }

    func began(_ touch: UITouch, with event: UIEvent?) {
        screen.onInteraction?()
        guard held == nil, aim(at: touch.location(in: screen)) else { return }
        let button: MouseButton = event?.buttonMask.contains(.secondary) == true ? .right : .left
        held = button
        screen.session.input?.press(button)
    }

    func moved(_ touch: UITouch) { aim(at: touch.location(in: screen)) }

    func ended() {
        held.map { screen.session.input?.release($0) }
        held = nil
    }

    @discardableResult
    private func aim(at location: CGPoint) -> Bool {
        guard let point = screen.viewport.screenPoint(at: location) else { return false }
        screen.movePointer(to: point)
        return true
    }

    /// The remote pointer is already drawn; the system one would only cover it.
    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? { .hidden() }

    func gestureRecognizer(
        _ first: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith second: UIGestureRecognizer
    ) -> Bool { true }
}
