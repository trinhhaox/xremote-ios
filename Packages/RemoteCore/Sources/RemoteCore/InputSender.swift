import Foundation

/// The two data channels, as seen by `InputSender`.
@MainActor
public protocol InputTransport: AnyObject {
    var isReliableOpen: Bool { get }
    var isFastOpen: Bool { get }
    /// Bytes still waiting in either channel.
    var bufferedBytes: UInt64 { get }
    func sendReliable(_ data: Data, isText: Bool)
    func sendFast(_ data: Data)
}

/// Orders, merges and repeats input so the host always ends up with the right pointer position and no stuck key.
@MainActor
public final class InputSender {
    /// Hover moves travel on a channel that may drop packets, so the last position is repeated after these delays.
    static let repeatDelays: [TimeInterval] = [0.01, 0.025, 0.05, 0.1, 0.19]

    private weak var transport: InputTransport?
    private var sequence = SequenceCounter()
    private var heldButtons: Set<MouseButton> = []
    private var heldKeys: [String] = []
    private var waitingMove: ScreenPoint?
    private var waitingWheel: (x: Double, y: Double)?
    private var unconfirmedHover: ScreenPoint?
    private var repeatsDue: [TimeInterval] = []
    public private(set) var position: ScreenPoint

    public init(transport: InputTransport, position: ScreenPoint = .center) {
        self.transport = transport
        self.position = position
    }

    public var modifiers: KeyModifiers {
        heldKeys.reduce(into: []) { $0.formUnion(KeyCode.modifier(for: $1)) }
    }

    // MARK: Pointer

    public func move(to point: ScreenPoint, now: TimeInterval) {
        position = point.clamped
        waitingMove = position
        repeatsDue = []
        tick(now: now)
    }

    public func press(_ button: MouseButton) {
        guard isReady, heldButtons.insert(button).inserted else { return }
        sendButton(button, isDown: true)
    }

    public func release(_ button: MouseButton) {
        guard heldButtons.remove(button) != nil else { return }
        sendButton(button, isDown: false)
    }

    public func click(_ button: MouseButton) {
        press(button)
        release(button)
    }

    public func scroll(deltaX: Double, deltaY: Double, now: TimeInterval) {
        guard deltaX.isFinite, deltaY.isFinite else { return }
        let waiting = waitingWheel ?? (0, 0)
        waitingWheel = (waiting.x + deltaX, waiting.y + deltaY)
        tick(now: now)
    }

    /// Call once per screen refresh: sends what was waiting for the network, and the repeats that are due.
    public func tick(now: TimeInterval) {
        guard isReady, transport?.bufferedBytes == 0 else { return }
        if waitingWheel != nil {
            settle()
        } else if let point = waitingMove {
            waitingMove = nil
            sendMove(point)
            if heldButtons.isEmpty { repeatsDue = Self.repeatDelays.map { now + $0 } }
        } else if let due = repeatsDue.first, due <= now {
            repeatsDue.removeAll { $0 <= now }
            if let point = unconfirmedHover { sendMove(point) }
        }
    }

    // MARK: Keyboard

    public func keyDown(_ code: String, isRepeat: Bool = false) {
        guard isReady else { return }
        let isHeld = heldKeys.contains(code)
        guard isHeld == isRepeat else { return }
        if !isHeld { heldKeys.append(code) }
        sendReliably(InputFrame.key(code, isDown: true, isRepeat: isRepeat, modifiers: modifiers))
    }

    public func keyUp(_ code: String) {
        guard let index = heldKeys.firstIndex(of: code) else { return }
        heldKeys.remove(at: index)
        sendReliably(InputFrame.key(code, isDown: false, modifiers: modifiers))
    }

    /// Presses and releases `code` with real modifier key frames around it, which Windows hosts need.
    public func tap(_ code: String, with extra: KeyModifiers = []) {
        holding(extra) {
            keyDown(code)
            keyUp(code)
        }
    }

    public func holding(_ extra: KeyModifiers, _ action: () -> Void) {
        let added = KeyCode.codes(for: extra.subtracting(modifiers))
        added.forEach { keyDown($0) }
        action()
        added.reversed().forEach(keyUp)
    }

    /// Sends finished text. Never pass text an input method is still composing.
    public func type(_ text: String) {
        for chunk in TextChunks.split(text) {
            guard let body = try? JSONEncoder().encode(["type": "text", "text": chunk]) else { continue }
            sendReliably(body, isText: true)
        }
    }

    /// Lets go of everything; call before leaving the screen, going to the background or closing the session.
    public func releaseAll() {
        heldButtons.forEach(release)
        heldKeys.reversed().forEach(keyUp)
        waitingMove = nil
        waitingWheel = nil
        repeatsDue = []
    }

    // MARK: Sending

    private var isReady: Bool { transport?.isReliableOpen ?? false }

    private func sendMove(_ point: ScreenPoint) {
        guard let transport else { return }
        let frame = InputFrame.move(to: point, modifiers: modifiers, sequence: sequence.next())
        if heldButtons.isEmpty, transport.isFastOpen {
            transport.sendFast(frame)
            unconfirmedHover = point
        } else {
            transport.sendReliable(frame, isText: false)
            unconfirmedHover = nil
        }
    }

    private func sendButton(_ button: MouseButton, isDown: Bool) {
        settle()
        transport?.sendReliable(
            InputFrame.button(button, isDown: isDown, at: position, modifiers: modifiers, sequence: sequence.next()),
            isText: false
        )
        repeatsDue = []
        unconfirmedHover = nil
    }

    private func sendReliably(_ data: Data?, isText: Bool = false) {
        guard let data else { return }
        settle()
        transport?.sendReliable(data, isText: isText)
    }

    /// Puts the latest pointer position, then any waiting scroll, on the reliable channel ahead of the next event.
    private func settle() {
        if let point = waitingMove ?? unconfirmedHover {
            transport?.sendReliable(
                InputFrame.move(to: point, modifiers: modifiers, sequence: sequence.next()), isText: false
            )
        }
        waitingMove = nil
        unconfirmedHover = nil
        repeatsDue = []
        if let wheel = waitingWheel {
            waitingWheel = nil
            InputFrame.wheel(deltaX: wheel.x, deltaY: wheel.y, at: position, modifiers: modifiers).map {
                transport?.sendReliable($0, isText: false)
            }
        }
    }
}
