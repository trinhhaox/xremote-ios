import AVFoundation

/// Playback only: the app has no use for the microphone.
enum SoundOutput {
    static func activate() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            AppLog.session.error("Sound output unavailable: \(error.localizedDescription, privacy: .public)")
        }
    }
}
