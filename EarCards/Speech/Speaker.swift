import AVFoundation

/// Text to speech that renders `AVSpeechSynthesizer` output into buffers and plays them on the
/// shared engine's speech node (so echo cancellation can remove it from the mic signal).
///
/// `stop()` is what barge-in calls the moment the user starts talking.
@MainActor
final class Speaker {
    private let synthesizer = AVSpeechSynthesizer()
    private let hub: AudioEngineHub
    private let converter: BufferConverter
    /// Incremented on every speak/stop so stale callbacks from a stopped utterance are ignored.
    private var generation = 0
    private var finish: CheckedContinuation<Void, Never>?

    private(set) var isSpeaking = false

    init(hub: AudioEngineHub) {
        self.hub = hub
        self.converter = BufferConverter(outputFormat: hub.playbackFormat)
        // Voices installed by the user are allowed; personal voices are not requested.
        synthesizer.usesApplicationAudioSession = true
    }

    /// Speaks `text` and returns when playback finishes, is stopped, or the task is cancelled.
    func speak(_ text: String, language: String, rate: Double) async {
        stop()
        guard !text.isEmpty, !Task.isCancelled else { return }
        generation += 1
        let myGeneration = generation
        isSpeaking = true

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.bestVoice(for: language)
        utterance.rate = Float(min(max(Double(AVSpeechUtteranceDefaultSpeechRate) * rate,
                                       Double(AVSpeechUtteranceMinimumSpeechRate)),
                                   Double(AVSpeechUtteranceMaximumSpeechRate)))
        utterance.postUtteranceDelay = 0

        let node = hub.speechNode
        let converter = converter
        hub.ensureRunning()
        if !node.isPlaying { node.play() }
        sessionLog.debug("speak: engine running \(self.hub.engine.isRunning), node playing \(node.isPlaying)")
        let scheduled = FrameCounter()
        let started = Date()

        sessionLog.debug("speak: \(text, privacy: .public)")
        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                finish = continuation
                synthesizer.write(utterance) { [weak self] buffer in
                    guard let pcm = buffer as? AVAudioPCMBuffer else { return }
                    if pcm.frameLength == 0 {
                        // End of synthesis: resume once everything scheduled has played.
                        node.scheduleBuffer(Self.silence(format: converter.outputFormat),
                                            completionCallbackType: .dataPlayedBack) { _ in
                            Task { @MainActor in self?.complete(generation: myGeneration) }
                        }
                        // Safety net: if playback stalls (route change, engine stopped by the
                        // system), don't hang the session; finish after the audio's length.
                        let deadline = scheduled.seconds + 1.5 - Date().timeIntervalSince(started)
                        Task { @MainActor in
                            try? await Task.sleep(for: .seconds(max(deadline, 0.5)))
                            if self?.generation == myGeneration { sessionLog.error("speak: playback stalled, timed out") }
                            self?.complete(generation: myGeneration)
                        }
                        return
                    }
                    if let converted = converter.convert(pcm) {
                        scheduled.add(converted.frameLength, rate: converted.format.sampleRate)
                        node.scheduleBuffer(converted, completionHandler: nil)
                    }
                }
            }
        } onCancel: {
            Task { @MainActor in self.stop() }
        }
    }

    /// Stops speech immediately (barge-in, skip, pause).
    func stop() {
        generation += 1
        synthesizer.stopSpeaking(at: .immediate)
        hub.speechNode.stop()
        isSpeaking = false
        let pending = finish
        finish = nil
        pending?.resume()
    }

    private func complete(generation finishedGeneration: Int) {
        guard finishedGeneration == generation else { return }
        sessionLog.debug("speak: finished")
        isSpeaking = false
        let pending = finish
        finish = nil
        pending?.resume()
    }

    private static func silence(format: AVAudioFormat) -> AVAudioPCMBuffer {
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 480)!
        buffer.frameLength = 480
        return buffer
    }

    /// Picks the highest quality installed voice for the language (Premium, then Enhanced).
    static func bestVoice(for language: String) -> AVSpeechSynthesisVoice? {
        let prefix = String(language.prefix(2))
        let voices = AVSpeechSynthesisVoice.speechVoices()
        let exact = voices.filter { $0.language == language }
        let sameLanguage = exact.isEmpty ? voices.filter { $0.language.hasPrefix(prefix) } : exact
        let best = sameLanguage.max { $0.quality.rawValue < $1.quality.rawValue }
        return best ?? AVSpeechSynthesisVoice(language: language)
    }
}

/// Seconds of audio scheduled so far, updated from the synthesizer's callback thread.
private final class FrameCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var total: Double = 0
    func add(_ frames: AVAudioFrameCount, rate: Double) { lock.withLock { total += Double(frames) / rate } }
    var seconds: Double { lock.withLock { total } }
}
