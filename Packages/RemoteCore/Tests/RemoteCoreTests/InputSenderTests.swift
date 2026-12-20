import Foundation
import Testing
@testable import RemoteCore

@MainActor private final class Recorder: InputTransport {
    var isReliableOpen = true
    var isFastOpen = true
    var bufferedBytes: UInt64 = 0
    var log: [String] = []
    var sequences: [UInt32] = []

    private func describe(_ data: Data) -> String {
        if [1, 2, 3].contains(data[0]) {
            sequences.append(data.suffix(4).enumerated().reduce(0) { $0 | UInt32($1.element) << (8 * $1.offset) })
        }
        return switch data[0] {
        case 1: "move"
        case 2: "down"
        case 3: "up"
        case 4: "wheel"
        case 5: "+" + String(decoding: data.dropFirst(4), as: UTF8.self) + "/\(data[1])"
        case 6: "-" + String(decoding: data.dropFirst(4), as: UTF8.self) + "/\(data[1])"
        default: "?"
        }
    }

    func sendReliable(_ data: Data, isText: Bool) { log.append(isText ? "text" : describe(data)) }
    func sendFast(_ data: Data) { log.append("fast " + describe(data)) }
}

@MainActor @Suite struct InputSenderTests {
    private let channel = Recorder()

    @Test func hoverUsesFastChannelThenSettlesBeforeClick() {
        let sender = InputSender(transport: channel)
        sender.move(to: ScreenPoint(x: 0.1, y: 0.1), now: 0)
        sender.click(.left)
        #expect(channel.log == ["fast move", "move", "down", "up"])
        #expect(channel.sequences == [1, 2, 3, 4])
    }

    @Test func dragStaysReliable() {
        let sender = InputSender(transport: channel)
        sender.press(.left)
        sender.move(to: .center, now: 0)
        sender.release(.left)
        #expect(channel.log == ["down", "move", "up"])
    }

    @Test func lastHoverIsRepeatedThenStops() {
        let sender = InputSender(transport: channel)
        sender.move(to: .center, now: 0)
        for step in 1...40 { sender.tick(now: Double(step) * 0.01) }
        #expect(channel.log.count == 1 + InputSender.repeatDelays.count)
    }

    @Test func congestionMergesMovesAndScrolls() {
        let sender = InputSender(transport: channel)
        channel.bufferedBytes = 100
        sender.move(to: .center, now: 0)
        sender.move(to: ScreenPoint(x: 1, y: 1), now: 0)
        sender.scroll(deltaX: 0, deltaY: 5, now: 0)
        sender.scroll(deltaX: 0, deltaY: 5, now: 0)
        #expect(channel.log.isEmpty)
        channel.bufferedBytes = 0
        sender.tick(now: 1)
        #expect(channel.log == ["move", "wheel"])
    }

    @Test func shortcutSendsModifierFrames() {
        let sender = InputSender(transport: channel)
        sender.tap("KeyC", with: .command)
        #expect(channel.log == ["+MetaLeft/8", "+KeyC/8", "-KeyC/8", "-MetaLeft/0"])
    }

    @Test func releaseAllLetsGoOfEverything() {
        let sender = InputSender(transport: channel)
        sender.keyDown("ShiftLeft")
        sender.press(.left)
        channel.log = []
        sender.releaseAll()
        sender.releaseAll()
        #expect(channel.log == ["up", "-ShiftLeft/0"])
    }

    @Test func nothingIsSentOrHeldWhileClosed() {
        let sender = InputSender(transport: channel)
        channel.isReliableOpen = false
        sender.press(.left)
        sender.keyDown("KeyA")
        sender.move(to: .center, now: 0)
        channel.isReliableOpen = true
        sender.releaseAll()
        #expect(channel.log.isEmpty)
    }
}
