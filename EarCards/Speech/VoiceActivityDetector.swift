@preconcurrency import AVFoundation
import Accelerate

/// Decides when the user starts and stops talking in always-listening mode.
///
/// An RMS energy gate over an adaptive noise floor: the floor follows the room level while nobody
/// is speaking, and speech must stay above a multiple of it for `startMs` to count. While the app
/// is speaking, the bar is raised, so residual echo that the canceller misses does not trigger
/// barge-in. About 700 ms of silence ends the utterance; very long utterances are cut off.
final class VoiceActivityDetector: @unchecked Sendable {
    enum Event: Sendable { case speechStarted, speechEnded }

    var startMs: Double = 150
    var endSilenceMs: Double = 700
    var maxUtteranceMs: Double = 12_000
    /// Speech must be this many times louder than the noise floor.
    var startRatio: Float = 3.5
    /// Extra factor while the app itself is talking.
    var playbackRatio: Float = 2.0
    /// Absolute minimum level that can count as speech.
    var minimumLevel: Float = 0.004

    private let lock = NSLock()
    private var noiseFloor: Float = 0.002
    private var speaking = false
    private var aboveMs: Double = 0
    private var belowMs: Double = 0
    private var utteranceMs: Double = 0
    private var playbackActive = false

    /// Patience for long answers: explanations need longer thinking pauses than one-word recall.
    func setTiming(endSilenceMs: Double, maxUtteranceMs: Double) {
        lock.withLock {
            self.endSilenceMs = endSilenceMs
            self.maxUtteranceMs = maxUtteranceMs
        }
    }

    func setPlaybackActive(_ active: Bool) {
        lock.withLock { playbackActive = active }
    }

    func reset() {
        lock.withLock {
            speaking = false
            aboveMs = 0
            belowMs = 0
            utteranceMs = 0
        }
    }

    /// Feeds one mic buffer and returns an event when the speaking state changes.
    func process(_ buffer: AVAudioPCMBuffer) -> Event? {
        guard let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return nil }
        var rms: Float = 0
        vDSP_rmsqv(channel, 1, &rms, vDSP_Length(buffer.frameLength))
        let ms = Double(buffer.frameLength) / buffer.format.sampleRate * 1000

        return lock.withLock { () -> Event? in
            let ratio = startRatio * (playbackActive ? playbackRatio : 1)
            let threshold = max(noiseFloor * ratio, minimumLevel * (playbackActive ? playbackRatio : 1))

            if !speaking {
                if rms > threshold {
                    aboveMs += ms
                    if aboveMs >= startMs {
                        speaking = true
                        belowMs = 0
                        utteranceMs = aboveMs
                        return .speechStarted
                    }
                } else {
                    aboveMs = 0
                    // Track the room level only while quiet.
                    noiseFloor = max(0.0005, noiseFloor * 0.97 + rms * 0.03)
                }
                return nil
            }

            utteranceMs += ms
            if rms < threshold * 0.7 { belowMs += ms } else { belowMs = 0 }
            if belowMs >= endSilenceMs || utteranceMs >= maxUtteranceMs {
                speaking = false
                aboveMs = 0
                return .speechEnded
            }
            return nil
        }
    }
}
