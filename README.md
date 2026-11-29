# EarCards

**Hands-free, eyes-free flashcards with spaced repetition.** EarCards reads each card aloud, listens to your spoken answer, grades it on-device, and schedules the card again with SM-2. You never have to look at the screen, so you can study with the phone in your pocket, while you walk, cook or commute, or if you are blind or have low vision.

Built for the Swift Student Challenge 2027. Everything runs **on-device and offline**: no accounts, no network, no API keys.

> Status: **architecture scaffold.** The types and protocols are in place and the project compiles. Most bodies are `// TODO`. See [Roadmap](#roadmap).

---

## The problem

Flashcard apps are built for the screen: you flip a card by tapping it and grade yourself by tapping a button. With VoiceOver that becomes a slow chain of swipes and double taps. Studying on the go (walking to class, at the gym, on a bus) means pulling the phone out over and over.

EarCards is built **voice first**. The screen is optional.

## How a session sounds

```
App:  "What organelle produces most of a cell's energy?"
You:  "the mitochondria"
App:  (correct chime) "Correct."  next card...
App:  "What molecule carries genetic information?"
You:  "uh... replay"
App:  "What molecule carries genetic information?"
You:  "deoxyribonucleic acid"
App:  (correct chime) "Correct."
You:  "how many left?"
App:  "Three cards left."
```

## Voice commands

| Say | Does |
|---|---|
| "next", "skip", "go forward" | Next card |
| "back", "previous", "go back" | Previous card |
| "replay", "repeat", "say that again" | Read the prompt again |
| "loop" / "loop off" | Keep repeating this card |
| "slower" / "faster" | Speech rate |
| "I don't know", "pass", "reveal" | Hear the answer (graded *again*) |
| "mark hard" / "mark easy" | Override the grade |
| "pause" / "resume" | Pause the session |
| "how many left" | Cards remaining |
| "stop", "I'm done" | End the session |

Phrases are listed in [`EarCards/Commands/CommandLexicon.json`](EarCards/Commands/CommandLexicon.json). The parser only treats a whole short utterance as a command, so an answer like "next of kin" is graded as an answer.

---

## Architecture

```mermaid
flowchart LR
    subgraph Audio["One AVAudioEngine (voice processing on)"]
        Mic[Mic input tap]
        Player[AVAudioPlayerNode]
    end

    Speaker["Speaker<br/>AVSpeechSynthesizer.write -> buffers"] --> Player
    Mic --> VAD[VoiceActivityDetector]
    Mic --> STT["Transcriber<br/>SpeechAnalyzer / SFSpeechRecognizer"]

    VAD -- speech started --> Barge[stop TTS: barge-in]
    STT --> Input["InputController<br/>PushToTalk | AlwaysListening"]
    Input -- utterance --> Coord[SessionCoordinator]

    Coord --> Parser[CommandParser]
    Parser -- command --> Coord
    Parser -- not a command --> Chain["GraderChain<br/>fuzzy, phonetic, embedding, Foundation Models"]
    Chain -- verdict --> SRS[SM2Scheduler]
    SRS --> Store[(SwiftData)]
    Coord --> Speaker
    Remote["RemoteCommandController<br/>AirPods / lock screen"] --> Coord
    Pocket["PocketModeController<br/>idle timer + proximity"] -.-> Coord
```

### Session state machine

```mermaid
stateDiagram-v2
    [*] --> speakingPrompt
    speakingPrompt --> listeningForAnswer: prompt done
    speakingPrompt --> listeningForAnswer: user starts talking (barge-in)
    listeningForAnswer --> grading: answer utterance
    grading --> speakingFeedback
    speakingFeedback --> speakingPrompt: next card (or same card if looping)
    speakingFeedback --> [*]: queue empty
    note right of listeningForAnswer
      Any state: a command utterance
      (next, back, replay, pause, stop...)
      jumps straight to its transition.
    end note
```

### Modules

| Folder | Responsibility |
|---|---|
| `App/` | Entry point, SwiftData container, `AppState` (input mode, rate, pocket mode) |
| `Session/` | `SessionCoordinator` state machine, `PocketModeController`, `RemoteCommandController` |
| `Audio/` | `AudioSessionManager` (category, interruptions, routes), `AudioEngineHub` (the single engine), earcons |
| `Speech/` | `Transcriber` protocol + two backends, `Speaker` (TTS), `VoiceActivityDetector` |
| `Input/` | `InputController` protocol, `PushToTalkInput`, `AlwaysListeningInput` |
| `Commands/` | `VoiceCommand`, `CommandParser`, phrase lexicon |
| `Grading/` | `AnswerGrader` protocol, `TextNormalizer`, the four graders, `GraderChain` |
| `SRS/` | `SM2Scheduler`, `ReviewQueue` |
| `Persistence/` | SwiftData `Deck` / `Card` / `ReviewLog`, `DeckImporter` (JSON, Quizlet-style TSV/CSV) |
| `Intents/` | `StartReviewIntent` ("Hey Siri, start my EarCards review") |
| `Features/` | Minimal SwiftUI screens: Home, Session, Decks, Settings |
| `Resources/` | Sample decks (so judges can start immediately), earcons |

---

## Key design decisions

### 1. Knowing when the user is speaking

There are two input modes, behind one `InputController` protocol.

**Hold to talk (fallback).** Hold anywhere on the screen to talk; lift to finish. Touch down starts a recognition pass and touch up finalizes it. It never triggers by accident, so it works in noisy places, and it is the simplest thing to get working first.

**Always listening with barge-in (main mode).** You can talk at any moment, including while the phone is still reading the card.
- The mic stays open on an `AVAudioEngine` with `inputNode.setVoiceProcessingEnabled(true)`. This turns on Apple's acoustic echo cancellation, the same processing FaceTime uses.
- Text to speech is not played with `AVSpeechSynthesizer.speak()`. Instead, `write(_:toBufferCallback:)` renders it into PCM buffers, which play through an `AVAudioPlayerNode` **on the same engine**. That gives the echo canceller the prompt as its reference signal, so it can subtract the phone's own voice and the mic hears only you.
- `VoiceActivityDetector` combines an energy gate with voice-processing speech-activity events. When speech starts, the coordinator stops TTS immediately (barge-in) and opens an utterance. About 700 ms of silence, or the transcriber finalizing, ends it.

### 2. Speech to text (on-device)

- **Primary:** iOS 26 `SpeechAnalyzer` + `SpeechTranscriber`. It is fast, on-device and built for live audio, and the model is installed through `AssetInventory`.
- **Fallback:** `SFSpeechRecognizer` with `requiresOnDeviceRecognition = true`. It covers devices where `SpeechTranscriber.isAvailable` is false, and decks with unusual vocabulary: it supports `contextualStrings`, so the deck's answers can bias recognition, which SpeechAnalyzer currently cannot do.
- `DictationTranscriber` (iOS 27) is a candidate to evaluate.

### 3. Text to speech

`AVSpeechSynthesizer`, using the best installed voice (Premium or Enhanced) for the deck's language. The rate is adjustable by voice ("slower", "faster").

### 4. Grading spoken answers

Speech recognition is imperfect, and people phrase answers differently, so grading is a chain of graders that runs cheapest first. Each grader returns a confident verdict, or `nil` for "not sure, ask the next one".

1. **`TextNormalizer`:** lowercase, strip punctuation and diacritics, spell out numbers ("2" and "two"), expand contractions, drop articles.
2. **`FuzzyGrader`:** exact match, any listed alternate, or a small token edit distance.
3. **`PhoneticGrader`:** Double Metaphone codes catch mishearings ("their" vs "there", "my toe condria").
4. **`EmbeddingGrader`:** `NLEmbedding` sentence similarity, for paraphrased definitions.
5. **`FoundationModelGrader`:** Apple's on-device Foundation Models, using guided generation into a `@Generable` verdict with one spoken feedback sentence. It runs only when everything above is unsure, and only on Apple Intelligence devices.

Verdicts (correct, partial, wrong) map to SM-2 grades: Good, Hard, Again. "Mark hard" and "mark easy" override the mapping.

### 5. Screen on, pocket, and the lock screen

| Need | How |
|---|---|
| Screen never auto-locks during a session | `UIApplication.shared.isIdleTimerDisabled = true` |
| Phone in a pocket: no accidental touches, screen off | `UIDevice.current.isProximityMonitoringEnabled = true`. Covering the sensor blanks the display and ignores touches, but **the app stays in the foreground** with mic and speaker live. |
| Keeps working when locked | `UIBackgroundModes: audio` + `AVAudioSession` category `.playAndRecord`. An engine that is already running keeps playing and recording after lock, the way voice-memo and navigation apps do; iOS shows the orange mic indicator. |
| Control without the screen | `MPRemoteCommandCenter`: AirPods and headphone buttons (play/pause, next, previous) and lock-screen Now Playing controls |
| Start without the screen | App Intent / Siri: "Start my EarCards review" |

So using it from the lock screen **is possible**. Two caveats, both on the device-test list:
- The audio engine and recognition must **start in the foreground**. iOS won't let an app start recording from the background.
- Calls, Siri and alarms interrupt the audio session, so `AudioSessionManager` resumes after them.

Pocket mode (proximity) is the default because it avoids the background question entirely.

### 6. Spaced repetition

SM-2 on each card's `SRSState` (ease, interval, repetitions, due date). Due cards come first, then a limited number of new cards. Every review is saved in `ReviewLog`, so a later switch to FSRS can learn from real history.

---

## Swift Student Challenge notes

- Judges run the app cold and briefly, so two **sample decks** ship in `Resources/SampleDecks/`, and the first launch can start a review in one tap.
- No network use anywhere. Speech recognition and Foundation Models are both on-device.
- Accessibility is the product: every control has a VoiceOver label, the visual UI uses huge high-contrast text, and earcons mark listening, correct and wrong.

## Roadmap

1. **Audio + TTS:** `AudioSessionManager`, `AudioEngineHub`, `Speaker` on the player node. The sample deck reads aloud.
2. **Hold to talk:** `PushToTalkInput` + `SpeechAnalyzerTranscriber` (+ `LegacySFTranscriber` fallback).
3. **Grading + SRS:** normalizer, fuzzy, phonetic, embedding, `GraderChain`, `SM2Scheduler`, with unit tests.
4. **Commands + full loop:** `CommandParser` (tests), `SessionCoordinator` wiring.
5. **Always listening:** voice processing, VAD, barge-in.
6. **Pocket & lock screen:** `PocketModeController`, `RemoteCommandController`, background audio.
7. **Foundation Models grader**, then the **App Intent**.

### Needs testing on a real device
- Echo cancellation quality with the iPhone speaker at full volume (barge-in reliability)
- SpeechAnalyzer continuing after the screen locks
- Recognition accuracy for short one-word answers

## Build

Requires Xcode 27 and iOS 26+. The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
brew install xcodegen
xcodegen generate
open EarCards.xcodeproj
```

Microphone and speech recognition need a real device. The simulator can run the UI and the unit tests (`EarCardsTests`).

## License

MIT
