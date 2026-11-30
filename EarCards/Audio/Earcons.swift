import AVFoundation

/// Short non-speech sounds that mark state changes for someone who is not looking at the screen.
enum Earcon: String, CaseIterable, Sendable {
    case listening
    case correct
    case partial
    case wrong
    case sessionDone

    /// (frequency in Hz, duration in seconds) for each tone in the earcon.
    var tones: [(Double, Double)] {
        switch self {
        case .listening: [(880, 0.07)]
        case .correct: [(660, 0.08), (990, 0.12)]
        case .partial: [(660, 0.1), (740, 0.1)]
        case .wrong: [(330, 0.18)]
        case .sessionDone: [(523, 0.1), (659, 0.1), (784, 0.18)]
        }
    }
}

/// Plays earcons through the shared engine so they are also echo cancelled.
/// Tones are synthesized once (soft sine with a short fade) and cached.
@MainActor
final class EarconPlayer {
    private let hub: AudioEngineHub
    private var cache: [Earcon: AVAudioPCMBuffer] = [:]

    init(hub: AudioEngineHub) {
        self.hub = hub
    }

    func play(_ earcon: Earcon) {
        guard hub.isRunning else { return }
        hub.ensureRunning()
        let buffer = cache[earcon] ?? render(earcon)
        cache[earcon] = buffer
        if !hub.earconNode.isPlaying { hub.earconNode.play() }
        hub.earconNode.scheduleBuffer(buffer, completionHandler: nil)
    }

    private func render(_ earcon: Earcon) -> AVAudioPCMBuffer {
        let format = hub.playbackFormat
        let rate = format.sampleRate
        let total = earcon.tones.reduce(0) { $0 + Int($1.1 * rate) }
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(total))!
        buffer.frameLength = AVAudioFrameCount(total)
        let samples = buffer.floatChannelData![0]
        var offset = 0
        for (frequency, duration) in earcon.tones {
            let count = Int(duration * rate)
            let fade = min(Int(0.01 * rate), count / 2)
            for i in 0..<count {
                let envelope = min(1, Double(min(i, count - 1 - i)) / Double(max(fade, 1)))
                samples[offset + i] = Float(0.25 * envelope * sin(2 * .pi * frequency * Double(i) / rate))
            }
            offset += count
        }
        return buffer
    }
}
