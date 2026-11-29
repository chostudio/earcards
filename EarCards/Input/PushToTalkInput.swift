@preconcurrency import AVFoundation

/// Hold-to-talk input: touch down anywhere starts a recognition pass, lifting the finger ends it
/// and delivers the utterance. No false triggers, so it is the reliable fallback mode.
@MainActor
final class PushToTalkInput: InputController {
    var onSpeechStart: (() -> Void)?
    var onUtterance: ((Utterance) -> Void)?
    var contextualStrings: [String] = []
    private(set) var isCapturing = false

    private let hub: AudioEngineHub
    private let transcriber: any Transcriber
    private var tapID: UUID?
    private var collectTask: Task<String, Never>?

    init(hub: AudioEngineHub, transcriber: any Transcriber) {
        self.hub = hub
        self.transcriber = transcriber
    }

    func activate() async throws {}

    func deactivate() async {
        if let tapID { hub.mic.remove(tapID) }
        tapID = nil
        await transcriber.finish()
        collectTask?.cancel()
        collectTask = nil
        isCapturing = false
    }

    /// Called by the full-screen hold surface on touch down.
    func pressBegan() {
        guard !isCapturing else { return }
        isCapturing = true
        onSpeechStart?()
        Task { await beginPass() }
    }

    /// Called on touch up: finalize and deliver the transcript.
    func pressEnded() {
        guard isCapturing else { return }
        isCapturing = false
        Task { await endPass() }
    }

    private func beginPass() async {
        do {
            let updates = try await transcriber.start(contextualStrings: contextualStrings)
            let transcriber = transcriber
            tapID = hub.mic.add { buffer, _ in transcriber.append(buffer) }
            collectTask = Task {
                var last = ""
                for await update in updates { last = update.text }
                return last
            }
            // The finger may already have lifted while the pass was starting.
            if !isCapturing { await endPass() }
        } catch {
            isCapturing = false
            onUtterance?(Utterance(transcript: ""))
        }
    }

    private func endPass() async {
        guard let collectTask else { return }
        // Keep feeding audio briefly so the last syllable is not clipped.
        try? await Task.sleep(for: .milliseconds(250))
        if let tapID { hub.mic.remove(tapID) }
        tapID = nil
        await transcriber.finish()
        let text = await collectTask.value
        self.collectTask = nil
        onUtterance?(Utterance(transcript: text))
    }
}
