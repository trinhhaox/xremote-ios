import RemoteCore
import SwiftUI

struct RemoteScreen: UIViewRepresentable {
    let session: RemoteSession
    let composer: TextComposer
    let mode: PointerMode
    let speed: Double
    let showsMouse: Bool
    let handle: ScreenHandle

    func makeUIView(context: Context) -> RemoteScreenView {
        let view = RemoteScreenView(session: session)
        handle.view = view
        view.addSubview(ComposerField(composer: composer))
        // A click moves the caret on the computer, so earlier typing can no longer be corrected from here.
        view.onInteraction = { [weak composer] in composer?.startOver() }
        view.onDoubleTap = { [weak composer, weak session] in
            guard let composer, let session, composer.isActive || session.cursorShape == "text" else { return false }
            composer.toggleKeyboard()
            return true
        }
        return view
    }

    func updateUIView(_ view: RemoteScreenView, context: Context) {
        view.mode = mode
        view.pointerSpeed = speed
        view.twoFingersMovePicture = showsMouse
        view.show(session.videoTrack)
        view.wantsKeys = session.phase.showsVideo && !composer.isActive
        view.update(
            videoSize: session.videoSize, shape: session.cursorShape, hidesCursor: session.isCursorInVideo
        )
    }

    static func dismantleUIView(_ view: RemoteScreenView, coordinator: ()) { view.show(nil) }
}
