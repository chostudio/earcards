import MediaPlayer

/// Maps AirPods / headphone / lock-screen buttons onto session commands and publishes
/// Now Playing info for the current card, so the session can be driven without the screen.
@MainActor
final class RemoteCommandController {
    /// Called with the command a remote button press stands for.
    var onCommand: ((VoiceCommand) -> Void)?

    func activate() {
        // TODO: register play/pause/nextTrack/previousTrack targets on MPRemoteCommandCenter.shared().
    }

    func updateNowPlaying(deckName: String, cardIndex: Int, cardCount: Int) {
        // TODO: set MPNowPlayingInfoCenter.default().nowPlayingInfo.
    }

    func deactivate() {
        // TODO: remove targets and clear Now Playing info.
    }
}
