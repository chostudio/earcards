import AVFoundation

/// Configures the shared AVAudioSession for simultaneous playback and recording, and reacts to
/// interruptions (calls, Siri) and route changes (AirPods connected or removed).
///
/// Category `.playAndRecord` plus the `audio` background mode is what lets a running session
/// keep listening and speaking after the phone locks.
@MainActor
final class AudioSessionManager {
    func configure() throws {
        // TODO: setCategory(.playAndRecord, mode: .voiceChat or .spokenAudio,
        //   options: [.defaultToSpeaker, .allowBluetoothA2DP, .allowBluetoothHFP]); setActive(true).
    }

    func deactivate() {
        // TODO: setActive(false, options: .notifyOthersOnDeactivation).
    }
}
