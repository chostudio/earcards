@preconcurrency import AVFoundation

/// Always-listening input with barge-in: the mic stays open (with echo cancellation) for the whole
/// session. The VAD detects speech onset and fires `onSpeechStart` so the coordinator can stop text
/// to speech; the utterance ends after a silence.
///
/// The last ~400 ms of audio before speech onset is kept and fed to the transcriber first, so the
/// opening syllable that triggered the VAD is not lost.
@MainActor
final class AlwaysListeningInput: InputController {
    var onSpeechStart: (() -> Void)?
    var onUtterance: ((Utterance) -> Void)?
    var contextualStrings: [String] = []
    private(set) var isCapturing = false

    private let hub: AudioEngineHub
    var transcriber: any Transcriber {
        didSet { pipeline.setTranscriber(transcriber) }
    }
    private let pipeline: Pipeline
    private var tapID: UUID?
    /// Utterance work runs one step at a time, in order.
    private var work: Task<Void, Never>?
    private var collect: Task<String, Never>?

    init(hub: AudioEngineHub, transcriber: any Transcriber) {
        self.hub = hub
        self.transcriber = transcriber
        self.pipeline = Pipeline(transcriber: transcriber)
    }

    /// Raise the VAD threshold while the app is talking.
    func setPlaybackActive(_ active: Bool) {
        pipeline.vad.setPlaybackActive(active)
    }

    /// Long answers wait for a 2 second pause (and allow a minute of talking); short answers end
    /// after 0.7 seconds of silence.
    func setLongAnswers(_ long: Bool) {
        setPause(ms: long ? 2_000 : 700, maxUtteranceMs: long ? 60_000 : 12_000)
    }

    func setPause(ms: Double, maxUtteranceMs: Double) {
        pipeline.vad.setTiming(endSilenceMs: ms, maxUtteranceMs: maxUtteranceMs)
    }

    func activate() async throws {
        pipeline.onEvent = { [weak self] event in
            Task { @MainActor in self?.handle(event) }
        }
        let pipeline = pipeline
        tapID = hub.mic.add { buffer, _ in pipeline.process(buffer) }
    }

    func deactivate() async {
        if let tapID { hub.mic.remove(tapID) }
        tapID = nil
        pipeline.onEvent = nil
        pipeline.endUtterance()
        await transcriber.finish()
        isCapturing = false
    }

    private func handle(_ event: VoiceActivityDetector.Event) {
        switch event {
        case .speechStarted:
            guard !isCapturing else { return }
            isCapturing = true
            onSpeechStart?()
            enqueue { [self] in
                do {
                    let updates = try await transcriber.start(contextualStrings: contextualStrings)
                    pipeline.beginUtterance()
                    collect = Task {
                        var last = ""
                        for await update in updates { last = update.text }
                        return last
                    }
                } catch {
                    collect = nil
                }
            }
        case .speechEnded:
            guard isCapturing else { return }
            isCapturing = false
            enqueue { [self] in
                pipeline.endUtterance()
                await transcriber.finish()
                let text = await collect?.value ?? ""
                collect = nil
                onUtterance?(Utterance(transcript: text))
            }
        }
    }

    private func enqueue(_ step: @escaping @MainActor () async -> Void) {
        let previous = work
        work = Task { @MainActor in
            await previous?.value
            await step()
        }
    }

    /// Runs on the audio thread: VAD on every buffer, pre-roll while idle, transcriber while speaking.
    final class Pipeline: @unchecked Sendable {
        let vad = VoiceActivityDetector()
        var onEvent: (@Sendable (VoiceActivityDetector.Event) -> Void)? {
            get { lock.withLock { _onEvent } }
            set { lock.withLock { _onEvent = newValue } }
        }

        private var transcriber: any Transcriber
        private let lock = NSLock()
        private var _onEvent: (@Sendable (VoiceActivityDetector.Event) -> Void)?
        private var inUtterance = false
        private var preroll: [AVAudioPCMBuffer] = []
        private var prerollFrames: AVAudioFrameCount = 0
        private let prerollSeconds = 0.4

        init(transcriber: any Transcriber) {
            self.transcriber = transcriber
        }

        func setTranscriber(_ new: any Transcriber) {
            lock.withLock { transcriber = new }
        }

        func process(_ buffer: AVAudioPCMBuffer) {
            let event = vad.process(buffer)
            let (streaming, transcriber) = lock.withLock { () -> (Bool, any Transcriber) in
                if !inUtterance, let copy = buffer.copy() as? AVAudioPCMBuffer {
                    preroll.append(copy)
                    prerollFrames += copy.frameLength
                    let limit = AVAudioFrameCount(prerollSeconds * buffer.format.sampleRate)
                    while prerollFrames > limit, let first = preroll.first {
                        prerollFrames -= first.frameLength
                        preroll.removeFirst()
                    }
                }
                return (inUtterance, self.transcriber)
            }
            if streaming { transcriber.append(buffer) }
            if let event { onEvent?(event) }
        }

        /// Flushes the pre-roll into the transcriber and starts streaming live audio.
        func beginUtterance() {
            let (buffered, transcriber) = lock.withLock { () -> ([AVAudioPCMBuffer], any Transcriber) in
                inUtterance = true
                defer { preroll.removeAll(); prerollFrames = 0 }
                return (preroll, self.transcriber)
            }
            buffered.forEach(transcriber.append)
        }

        func endUtterance() {
            lock.withLock { inUtterance = false }
        }
    }
}
