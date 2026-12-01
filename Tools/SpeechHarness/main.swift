// Mac test harness: runs EarCards' real speech pipeline (transcriber, command parser, graders,
// VAD) on audio files, so it can be checked without an iPhone. Built by Scripts/speech-harness.sh.
//
//   harness transcribe <audio>...        print the transcript of each file
//   harness cases <cases.json>           transcribe, parse and grade a list of test cases
//   harness vad <audio>                  print VAD start/end events with timestamps
//   harness explain <deck.json> <answers.json>   grade good/partial/wrong answers for every card
//   harness builder <audio>...           transcribe and parse voice deck builder replies
@preconcurrency import AVFoundation
import Foundation

struct TestCase: Codable {
    var audio: String
    /// Expected answer for the card; nil when the clip is a command.
    var answer: String?
    var alternates: [String]?
    /// "command:<name>" or "verdict:<correct|partial|wrong>".
    var expect: String
}

func readMono(_ path: String, rate: Double = 48_000) throws -> AVAudioPCMBuffer {
    let file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
    let source = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
    try file.read(into: source)
    let target = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
    guard let mono = BufferConverter(outputFormat: target).convert(source) else { throw NSError(domain: "convert", code: 1) }
    return mono
}

func chunks(_ buffer: AVAudioPCMBuffer, size: AVAudioFrameCount) -> [AVAudioPCMBuffer] {
    var out: [AVAudioPCMBuffer] = []
    var start: AVAudioFrameCount = 0
    while start < buffer.frameLength {
        let count = min(size, buffer.frameLength - start)
        let chunk = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: count)!
        chunk.frameLength = count
        memcpy(chunk.floatChannelData![0], buffer.floatChannelData![0] + Int(start), Int(count) * 4)
        out.append(chunk)
        start += count
    }
    return out
}

func transcribe(_ path: String, transcriber: any Transcriber, contextual: [String] = []) async throws -> String {
    let audio = try readMono(path)
    let updates = try await transcriber.start(contextualStrings: contextual)
    // Leading silence, like the pre-roll a real utterance has before the first word.
    let lead = AVAudioPCMBuffer(pcmFormat: audio.format, frameCapacity: 14_400)!
    lead.frameLength = 14_400
    transcriber.append(lead)
    let collector = Task { () -> String in
        var last = ""
        for await update in updates { last = update.text }
        return last
    }
    for chunk in chunks(audio, size: 4800) { transcriber.append(chunk) }
    // Trailing silence, as a real utterance would have before the pass ends.
    let silence = AVAudioPCMBuffer(pcmFormat: audio.format, frameCapacity: 24_000)!
    silence.frameLength = 24_000
    transcriber.append(silence)
    await transcriber.finish()
    return await collector.value
}

func makeTranscriber() async -> any Transcriber {
    let kind = SpeechAnalyzerTranscriber.Kind(rawValue: ProcessInfo.processInfo.environment["KIND"] ?? "dictation") ?? .dictation
    let locale = ProcessInfo.processInfo.environment["LOCALE"] ?? "en-US"
    let transcriber = await TranscriberFactory.make(locale: Locale(identifier: locale), kind: kind)
    do { try await transcriber.prepare() } catch { print("prepare failed: \(error)") }
    print("transcriber: \(type(of: transcriber)) \((transcriber as? SpeechAnalyzerTranscriber)?.kind.rawValue ?? "")")
    return transcriber
}

let args = CommandLine.arguments.dropFirst()
switch args.first {
case "transcribe":
    let transcriber = await makeTranscriber()
    for path in args.dropFirst() {
        let start = Date()
        let text = try await transcribe(path, transcriber: transcriber)
        print(String(format: "[%.2fs] %@\n%@\n", Date().timeIntervalSince(start), (path as NSString).lastPathComponent, text))
    }

case "cases":
    let data = try Data(contentsOf: URL(fileURLWithPath: String(args.dropFirst().first!)))
    let cases = try JSONDecoder().decode([TestCase].self, from: data)
    let transcriber = await makeTranscriber()
    let parser = CommandParser.bundled(Bundle.module)
    var passed = 0
    for test in cases {
        let useContext = ProcessInfo.processInfo.environment["CONTEXT"] != "0"
        let heard = try await transcribe(test.audio, transcriber: transcriber,
                                         contextual: useContext ? [test.answer].compactMap { $0 } + (test.alternates ?? []) + parser.phrases : [])
        var outcome: String
        if let command = parser.parse(heard) {
            outcome = "command:\(command.rawValue)"
        } else if let answer = test.answer {
            let basic = await GraderChain.offlineBasic.grade(spoken: heard, expected: answer, alternates: test.alternates ?? [])
            let full = await GraderChain.standard.grade(spoken: heard, expected: answer, alternates: test.alternates ?? [])
            outcome = "verdict:\(full.verdict.rawValue)"
            if basic.verdict != full.verdict { outcome += " (basic: \(basic.verdict.rawValue))" }
            if let feedback = full.feedback { outcome += " \"\(feedback)\"" }
        } else {
            outcome = "answer (no card)"
        }
        let ok = test.expect.split(separator: "|").contains { outcome.hasPrefix($0) || outcome.hasPrefix("verdict:" + $0) }
        if ok { passed += 1 }
        print("\(ok ? "PASS" : "FAIL")  \((test.audio as NSString).lastPathComponent)  heard: \"\(heard)\"  ->  \(outcome)  (expected \(test.expect))")
    }
    print("\n\(passed)/\(cases.count) passed")

case "vad":
    let audio = try readMono(String(args.dropFirst().first!))
    let vad = VoiceActivityDetector()
    if args.count > 2 { vad.setPlaybackActive(true) }
    var time = 0.0
    for chunk in chunks(audio, size: 480) {
        if let event = vad.process(chunk) { print(String(format: "%7.2fs  %@", time, String(describing: event))) }
        time += Double(chunk.frameLength) / 48_000
    }
    print(String(format: "end %.2fs", time))

case "explain":
    // OFFLINE=1 forces the coverage fallback; AUDIO=1 speaks each answer with `say` and
    // transcribes it with the long-form recognizer first (end to end).
    struct DeckFile: Codable { struct C: Codable { var front: String; var back: String; var keyPoints: [String]? }; var cards: [C] }
    struct Answers: Codable { var card: Int; var good: String; var partial: String; var wrong: String }
    let rest = Array(args.dropFirst())
    let deck = try JSONDecoder().decode(DeckFile.self, from: Data(contentsOf: URL(fileURLWithPath: rest[0])))
    let answers = try JSONDecoder().decode([Answers].self, from: Data(contentsOf: URL(fileURLWithPath: rest[1])))
    let env = ProcessInfo.processInfo.environment
    let grader = ExplanationGrader(useModel: env["OFFLINE"] != "1")
    let audio = env["AUDIO"] == "1"
    var transcriber: (any Transcriber)?
    if audio {
        transcriber = await TranscriberFactory.make(locale: Locale(identifier: "en-US"), kind: .speech)
        try await transcriber!.prepare()
    }
    var matrix: [String: Int] = [:]
    var exact = 0, total = 0
    let started = Date()
    for a in answers {
        let card = deck.cards[a.card]
        let input = ExplanationGrader.Card(question: card.front, answer: card.back, keyPoints: card.keyPoints ?? [])
        for (kind, text) in [("correct", a.good), ("partial", a.partial), ("wrong", a.wrong)] {
            var spoken = text
            if audio, let transcriber {
                let file = NSTemporaryDirectory() + "explain-\(a.card)-\(kind).aiff"
                let say = Process()
                say.executableURL = URL(fileURLWithPath: "/usr/bin/say")
                say.arguments = ["-o", file, text]
                try say.run(); say.waitUntilExit()
                spoken = try await transcribe(file, transcriber: transcriber)
            }
            let result = await grader.grade(input, spoken: spoken)
            total += 1
            if result.verdict.rawValue == kind { exact += 1 }
            matrix["\(kind)->\(result.verdict.rawValue)", default: 0] += 1
            let mark = result.verdict.rawValue == kind ? "ok  " : "MISS"
            print("\(mark) card \(a.card) \(kind) -> \(result.verdict.rawValue)\(audio ? "  heard: \"\(spoken)\"" : "")  | \(result.feedback ?? "")")
        }
    }
    print("\n\(exact)/\(total) exact, \(String(format: "%.1f", Date().timeIntervalSince(started) / Double(total)))s per answer")
    for key in matrix.keys.sorted() { print("  \(key): \(matrix[key]!)") }

case "builder":
    let transcriber = await makeTranscriber()
    for path in args.dropFirst() {
        let text = try await transcribe(path, transcriber: transcriber, contextual: BuilderReply.allPhrases)
        print("\((path as NSString).lastPathComponent)  heard: \"\(text)\"  ->  \(BuilderReply.parse(text))")
    }

default:
    print("usage: harness transcribe <audio>... | cases <cases.json> | vad <audio> [playback]")
}
