import AVFoundation

/// Configures the shared AVAudioSession for simultaneous playback and recording, and reacts to
/// interruptions (calls, Siri) and route changes (AirPods connected or removed).
///
/// Category `.playAndRecord` plus the `audio` background mode is what lets a running session
/// keep listening and speaking after the phone locks.
@MainActor
final class AudioSessionManager {
    /// Called when an interruption begins (the engine has been stopped by the system).
    var onInterruptionBegan: (() -> Void)?
    /// Called when an interruption ends; `shouldResume` mirrors the system's hint.
    var onInterruptionEnded: ((_ shouldResume: Bool) -> Void)?
    /// Called when the output route changes (for example headphones unplugged).
    var onRouteChange: (() -> Void)?

    private var observers: [NSObjectProtocol] = []

    func configure() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .default,
            options: [.defaultToSpeaker, .allowBluetoothA2DP, .allowBluetoothHFP]
        )
        try session.setPreferredIOBufferDuration(0.01)
        try session.setActive(true)
        observe()
    }

    /// Asks for microphone access; returns whether it was granted.
    func requestMicrophonePermission() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    func deactivate() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func observe() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            let info = note.userInfo ?? [:]
            let typeRaw = info[AVAudioSessionInterruptionTypeKey] as? UInt ?? 0
            let optionsRaw = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            MainActor.assumeIsolated {
                guard let self else { return }
                switch AVAudioSession.InterruptionType(rawValue: typeRaw) {
                case .began:
                    self.onInterruptionBegan?()
                case .ended:
                    let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
                    self.onInterruptionEnded?(options.contains(.shouldResume))
                default:
                    break
                }
            }
        })
        observers.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.onRouteChange?() }
        })
    }
}
