import CoreGraphics
import Foundation
import Testing
@testable import RemoteCore

@Suite struct SupportTests {
    @Test func vietnameseEditsBecomeSmallDiffs() {
        #expect(TextEdit(from: "tie", to: "tiê") == TextEdit(from: "xxe", to: "xxê"))
        let edit = TextEdit(from: "Viêt", to: "Việt")
        #expect(edit.deleteCount == 2)
        #expect(edit.insertion == "ệt")
        #expect(TextEdit(from: "", to: "").deleteCount == 0)
    }

    @Test func chunksKeepCharactersWhole() {
        let text = String(repeating: "👨‍👩‍👧", count: 300)
        let chunks = TextChunks.split(text)
        #expect(chunks.joined() == text)
        #expect(chunks.allSatisfy { $0.utf16.count <= 1024 })
        #expect(TextChunks.split("").isEmpty)
    }

    @Test func linuxPlanSplitsKeysFromPaste() {
        let plan = LinuxTextStep.plan("aệB")
        #expect(plan == [.keys([KeyCode.stroke(for: "a")!]), .paste("ệ"), .keys([KeyCode.stroke(for: "B")!])])
    }

    @Test func hidUsagesMap() {
        #expect(KeyCode.code(hidUsage: 0x04) == "KeyA")
        #expect(KeyCode.code(hidUsage: 0x1D) == "KeyZ")
        #expect(KeyCode.code(hidUsage: 0x26) == "Digit9")
        #expect(KeyCode.code(hidUsage: 0x45) == "F12")
        #expect(KeyCode.code(hidUsage: 0x01) == nil)
    }

    @Test func hostMessages() {
        #expect(HostMessage(Data("session-replaced".utf8)) == .sessionReplaced)
        #expect(HostMessage(Data(#"{"type":"direction-switched"}"#.utf8)) == .directionSwitched)
        #expect(HostMessage(Data(#"{"type":"cursor-shape","cursor":"text"}"#.utf8)) == .cursorShape("text"))
        #expect(HostMessage(Data("{broken".utf8)) == nil)
        #expect(HostMessage(Data(#"{"type":"new-thing"}"#.utf8)) == nil)
    }

    @Test func clipboardMessages() {
        #expect(HostMessage(Data(#"{"type":"clipboard-text","text":"chào"}"#.utf8)) == .clipboardText("chào"))
        #expect(HostMessage(Data(#"{"type":"clipboard-text","fetch":true}"#.utf8)) == .clipboardText(nil))
        let one = RemoteFile(name: "a", size: 1, token: "t"), two = RemoteFile(name: "b", size: 2, token: "u")
        #expect(HostMessage(Data(#"{"type":"clipboard-file","name":"a","size":1,"token":"t"}"#.utf8)) == .clipboardFiles([one]))
        let many = #"{"type":"clipboard-file","name":"a","size":1,"token":"t","files":[{"name":"a","size":1,"token":"t"},{"name":"b","size":2,"token":"u"}]}"#
        #expect(HostMessage(Data(many.utf8)) == .clipboardFiles([one, two]))
        #expect(HostMessage(Data(#"{"type":"clipboard-file","name":"a"}"#.utf8)) == nil)
    }

    @Test(arguments: [("../..", "file"), ("", "file"), ("C:\\x\\y.txt", "y.txt"), ("ảnh.png", "ảnh.png")])
    func remoteNamesAreSafe(_ name: String, _ expected: String) {
        #expect(RemoteFile(name: name, size: 0, token: "").safeName == expected)
    }

    @Test func offerIsRaisedToLargeDisplays() {
        let sdp = ["a=rtpmap:96 H264/90000", "a=fmtp:96 level-asymmetry-allowed=1;packetization-mode=1;profile-level-id=640c1f",
                   "a=rtpmap:98 H265/90000", "a=fmtp:98 level-id=93;profile-id=1;tier-flag=0",
                   "a=rtpmap:99 rtx/90000", "a=fmtp:99 apt=96",
                   "a=rtpmap:111 opus/48000/2", "a=fmtp:111 minptime=10;useinbandfec=1", ""].joined(separator: "\r\n")
        let tuned = SessionDescriptionTuning.tuned(sdp)
        #expect(tuned.contains("packetization-mode=1;profile-level-id=640c34\r\n"))
        #expect(tuned.contains("a=fmtp:98 level-id=153;profile-id=1;tier-flag=0"))
        #expect(tuned.contains("a=fmtp:99 apt=96\r\n"))
        #expect(tuned.contains("useinbandfec=1;stereo=1"))
        #expect(SessionDescriptionTuning.tuned(tuned) == tuned)
    }

    @Test func offerEncodesExactFieldNames() throws {
        var offer = OfferRequest(sdp: "v=0", displayID: "d", fps: 60, audio: true, clientId: "ios-12345678")
        offer.preferredCodec = .h265
        let json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(offer)) as? [String: Any])
        #expect(Set(json.keys) == ["sdp", "displayID", "fps", "audio", "clientId", "showCursor", "preferredCodec"])
        #expect(json["preferredCodec"] as? String == "H265")
    }

    @Test func reconnectStops() {
        var policy = ReconnectPolicy()
        for _ in ReconnectPolicy.delays { #expect(policy.nextDelay() != nil) }
        #expect(policy.nextDelay() == nil)
        policy.reset()
        #expect(policy.nextDelay() == ReconnectPolicy.delays[0])
    }

    @Test func viewportMapsAndZooms() throws {
        var view = Viewport(container: CGSize(width: 400, height: 800), video: CGSize(width: 1600, height: 1000))
        #expect(view.contentFrame == CGRect(x: 0, y: 275, width: 400, height: 250))
        #expect(view.screenPoint(at: CGPoint(x: 200, y: 100)) == nil)
        #expect(view.screenPoint(at: CGPoint(x: 100, y: 400)) == ScreenPoint(x: 0.25, y: 0.5))

        let anchor = CGPoint(x: 100, y: 400)
        view.scale(by: 2, around: anchor)
        let held = try #require(view.screenPoint(at: anchor))
        #expect(abs(held.x - 0.25) < 1e-9 && abs(held.y - 0.5) < 1e-9)

        view.reveal(ScreenPoint(x: 1, y: 0.5), margin: 40)
        #expect(view.contentFrame.maxX == 400)
        view.scale(by: 0.01, around: anchor)
        #expect(view.zoom == 1 && view.offset == .zero)
    }

    @Test func smallPictureMovesButStaysVisible() {
        // Fits at 400 x 250, so there are 275 points free above and below.
        var view = Viewport(container: CGSize(width: 400, height: 800), video: CGSize(width: 1600, height: 1000))
        view.pan(by: CGPoint(x: 50, y: -100))
        #expect(view.contentFrame == CGRect(x: 0, y: 175, width: 400, height: 250))
        view.pan(by: CGPoint(x: 0, y: -1000))
        #expect(view.contentFrame.minY == 0)
        // Nothing is cut off, so the pointer at the edge does not push the picture away.
        view.reveal(ScreenPoint(x: 0.5, y: 0), margin: 48)
        #expect(view.contentFrame.minY == 0)
    }

    @Test func emptyViewportIsSafe() {
        let view = Viewport()
        #expect(view.screenPoint(at: .zero) == nil)
        #expect(view.moving(.center, by: CGPoint(x: 5, y: 5)) == .center)
    }
}
