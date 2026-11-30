import MediaPlayer

/// Maps AirPods / headphone / lock-screen buttons onto session commands and publishes
/// Now Playing info for the current card, so the session can be driven without the screen.
///
/// Play/pause toggles pause, next/previous track move between cards.
@MainActor
final class RemoteCommandController {
    /// Called with the command a remote button press stands for.
    var onCommand: ((VoiceCommand) -> Void)?

    private var targets: [(MPRemoteCommand, Any)] = []

    func activate() {
        guard targets.isEmpty else { return }
        let center = MPRemoteCommandCenter.shared()
        let bindings: [(MPRemoteCommand, VoiceCommand)] = [
            (center.togglePlayPauseCommand, .pause),
            (center.pauseCommand, .pause),
            (center.playCommand, .resume),
            (center.nextTrackCommand, .next),
            (center.previousTrackCommand, .back),
        ]
        for (remote, command) in bindings {
            remote.isEnabled = true
            let token = remote.addTarget { [weak self] _ in
                Task { @MainActor in self?.onCommand?(command) }
                return .success
            }
            targets.append((remote, token))
        }
    }

    func updateNowPlaying(deckName: String, cardIndex: Int, cardCount: Int) {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: "Card \(cardIndex) of \(cardCount)",
            MPMediaItemPropertyArtist: deckName,
            MPNowPlayingInfoPropertyPlaybackRate: 1.0,
        ]
        MPNowPlayingInfoCenter.default().playbackState = .playing
    }

    func deactivate() {
        for (remote, token) in targets { remote.removeTarget(token) }
        targets.removeAll()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
    }
}
