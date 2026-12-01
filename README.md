# EarCards

**Hands-free, eyes-free flashcards with spaced repetition.** EarCards reads each card aloud, listens to your spoken answer, grades it on-device, and schedules the card again with SM-2. You never have to look at the screen, so you can study with the phone in your pocket, while you walk, cook or commute, or if you are blind or have low vision.

Built for the Swift Student Challenge 2027. Everything runs **on-device and offline**: no accounts, no network, no API keys.

> Status: **first full implementation, not yet tested on a device.** Every roadmap milestone is written and compiles (Swift 6, iOS 26). The pure logic (grading, scheduling, command parsing) is covered by 24 passing unit tests. Audio, speech and barge-in still need a real iPhone: see [Device test checklist](#device-test-checklist).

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
| "help", "what can I say" | Hear the command list |

Phrases are listed in [`EarCards/Commands/CommandLexicon.json`](EarCards/Commands/CommandLexicon.json). The parser only treats a whole short utterance as a command, so an answer like "next of kin" is graded as an answer.

## Making decks

Decks can be made three ways, and every step works by voice:

- **Build decks by voice** (Decks screen) or **Add cards by voice** (inside a deck): a spoken conversation. EarCards asks "Say new deck, or the name of a deck to edit", then "Say add card, rename, or done". To add a card it asks for the question, then the answer, reads both back, and waits for **save**, **redo** or **discard**. Saying **done** saves the card and stops.
- **Typing, with a mic on every field:** **+** makes a new deck (name and answer style), the pencil renames a deck, **Add card** opens the card editor, and tapping a card edits it. Each text field has a mic button that asks for the field out loud and fills it.
- **Import:** paste a Quizlet export.

A deck's **answer style** is either *short answers* (exact recall, graded by the chain below) or *explain in my own words* (graded on ideas by Apple Intelligence; see [Explain decks](#explain-decks)).

## Sample decks

| Deck | Cards | Style |
|---|---|---|
| Biology Basics | 5 | short answers |
| Spanish Greetings | 4 | short answers, answered in Spanish |
| World Capitals | 10 | short answers |
| **System Design** | 26 | explain: scenario to component ("the feed is read 100 times per write, what do you add?"), component to scenario ("when would you use consistent hashing?"), and definitions in your own words (CAP, ACID, SLA/SLO/SLI) |
| **Common Bugs** | 19 | explain: each question describes the code (a service on two servers, a function's steps, a Python default argument) and you say what's wrong and how to fix it. Race conditions across processes, idempotency, cache races, money and time math, mutation during iteration, N+1 queries, pagination, retries, webhook signatures |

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

- **Primary:** iOS 26 `SpeechAnalyzer` + `SpeechTranscriber`. It is fast, on-device and built for live audio. The language model is an on-device asset installed through `AssetInventory`: **the first run may download it** if it isn't already on the device. Run the app once on Wi-Fi before going offline (or before a demo).
- **Fallback:** `SFSpeechRecognizer` with `requiresOnDeviceRecognition = true`. It covers devices where `SpeechTranscriber.isAvailable` is false, and decks with unusual vocabulary: it supports `contextualStrings`, so the deck's answers can bias recognition, which SpeechAnalyzer currently cannot do.
- `DictationTranscriber` (iOS 27) is a candidate to evaluate.

### 3. Text to speech

`AVSpeechSynthesizer`, using the best installed voice (Premium or Enhanced) for the deck's language. The rate is adjustable by voice ("slower", "faster").

### 4. Grading spoken answers

Speech recognition is imperfect, and people phrase answers differently, so grading is a chain of graders that runs cheapest first. Each grader returns a confident verdict, or `nil` for "not sure, ask the next one".

1. **`TextNormalizer`:** lowercase, strip punctuation and diacritics, spell out numbers ("2" becomes "two", "1945" becomes "nineteen forty five"), expand contractions, drop articles and fillers.
2. **`FuzzyGrader`:** exact match, any listed alternate, the answer inside a short hedge ("I think it's..."), or a small edit distance. "Not X" is never accepted as X.
3. **`PhoneticGrader`:** Metaphone codes catch mishearings ("their" vs "there", "my toe condria").
4. **`EmbeddingGrader`:** `NLEmbedding` sentence similarity, for paraphrased definitions.
5. **`FoundationModelGrader`:** Apple's on-device Foundation Models, using guided generation into a `@Generable` verdict with one spoken feedback sentence. It runs only when everything above is unsure, and only on Apple Intelligence devices.

Verdicts (correct, partial, wrong) map to SM-2 grades: Good, Hard, Again. "Mark hard" and "mark easy" override the mapping. If no grader is confident, the most hopeful tentative result is used, so a "close" still counts as partial.

#### Explain decks

For decks in the *explain* style, `ExplanationGrader` replaces the chain. Apple's on-device model gets the question, the model answer and the card's key points, and judges ideas rather than wording (naming a concept is not explaining it; naming a bug is not fixing it). Answers under six words are capped at partial. A partial verdict names the missed key points (one short model check per point); a correct verdict also reads the key points back, because the model is lenient with incomplete answers. Long answers use the long-form `SpeechTranscriber` and the VAD waits for a two second pause.

Without Apple Intelligence, a key-point coverage check (content words matched by stem) stands in.

Measured with `Scripts/speech-harness.sh explain` on a good, an incomplete and a wrong answer for **every card** in both decks (135 answers), plus 24 fresh answers written after tuning:

| Grader | Good answers marked correct | Wrong answers marked correct | Incomplete answers marked partial |
|---|---|---|---|
| Apple Intelligence (final prompt) | **45 / 45**, fresh 8 / 8 | **1 / 45**, fresh 0 / 8 | 38 / 45, fresh 2 / 8 |
| Same prompt without the "naming is not explaining" rule | 45 / 45 | 0 / 45 (2 graded partial) | 17 / 45 |
| Per-key-point checks only | 31 / 45 | 0 / 45 | 20 / 45 |
| Offline coverage fallback | 43 / 45, fresh 6 / 8 | 1 / 45, fresh 2 / 8 | 27 / 45, fresh 5 / 8 |

Speaking the fresh answers with `say` and transcribing them first gave the same verdicts (about 1.5 s per answer on an M-series Mac, including recognition).

When a card's answer is itself a command word (for example "back", or "easy"), saying it while the app waits for an answer is graded, not obeyed.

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

- Judges run the app cold and briefly, so three **sample decks** (Biology Basics, Spanish Greetings, World Capitals) ship in `Resources/SampleDecks/`, and the first launch can start a review in one tap. The first launch also opens a **welcome screen** that explains the review loop and lists every voice command; it reads itself aloud unless VoiceOver is on, and reopens from the ? button. Saying "help" in a review speaks the command list.
- No network use anywhere. Speech recognition and Foundation Models are both on-device.
- Accessibility is the product: every control has a VoiceOver label, the visual UI uses huge high-contrast text, and earcons mark listening, correct and wrong.

## Roadmap

- [x] **Audio + TTS:** `AudioSessionManager`, `AudioEngineHub`, `Speaker` on the player node, earcons
- [x] **Hold to talk:** `PushToTalkInput` + `SpeechAnalyzerTranscriber` (+ `LegacySFTranscriber` fallback)
- [x] **Grading + SRS:** normalizer, fuzzy, Metaphone, embedding, Foundation Models, `GraderChain`, `SM2Scheduler`, `ReviewQueue` (unit tested)
- [x] **Commands + full loop:** `CommandParser` (unit tested), `SessionCoordinator`
- [x] **Always listening:** voice processing, adaptive VAD with pre-roll, barge-in
- [x] **Pocket & lock screen:** `PocketModeController`, `RemoteCommandController`, background audio
- [x] **App Intent:** "Start my EarCards review"
- [ ] Device testing and tuning (below)
- [ ] Deck editor (edit single cards), per-deck answer language, FSRS

### What has been tested without a phone

Using `Scripts/speech-harness.sh`, which runs the app's real transcriber, command parser, graders and VAD on audio files on a Mac:

| Test | Result |
|---|---|
| Commands and answers, 4 synthetic voices (US, UK, AU, IE), 164 clips | **160 / 164** correct (from 121/152 before tuning) |
| Same clips with pink background noise | **34 / 35** |
| Spanish deck, recognized in es-MX (English and Spanish voices) | **25 / 27**; English commands still work |
| VAD: quiet room | speech start detected ~140 ms after onset, end ~0.5–0.7 s after |
| VAD: app's own voice as residual echo 25 dB down | no false barge-in |
| VAD: user talks over that echo | barge-in detected in 180 ms |
| VAD: echo only 12 dB down (weak echo cancellation) | **false barge-in**: depends on the real iPhone's AEC |

What testing changed:
- **Recognizer:** switched to `DictationTranscriber` (short-form) plus contextual strings (deck answers and command phrases). The general `SpeechTranscriber` ignores contextual strings.
- **Engine restart:** the audio engine now restarts after configuration changes. Enabling voice processing or a route change stops it, and the session went silent.
- **Audio-thread crash:** the mic tap is built outside the main actor. Swift 6 trapped when iOS called it on the audio thread.
- **Speech deadline:** a stalled playback can no longer hang the session.

The remaining misses are mostly a UK voice heard by the US-English model ("loop" heard as "blue", "pause" as "cause"). Longer phrasings like "loop this" and "pause it" work for every voice.

| Voice deck builder: 12 phrases (commands, a deck name, a question) x 4 voices | **48 / 48** parsed correctly |

### Device test checklist
1. **Hold to talk:** hold, say the answer, let go. You should hear a correct or wrong chime and feedback.
2. **Always listening:** answer while the question is still being read. The app's voice should cut off immediately.
3. **Barge-in false triggers:** stay silent with the speaker at full volume. The app's own voice must not trigger listening. If it does, raise `playbackRatio` in `VoiceActivityDetector`.
4. **Commands:** next, back, replay, loop, slower, faster, "I don't know", "mark easy", pause / resume, "how many left", stop.
5. **Pocket mode:** start a session, cover the top of the screen or put the phone in a pocket. The screen should go dark and the session keep going.
6. **Lock screen:** start a session, press the side button. Speaking and listening should continue (orange mic dot).
7. **AirPods:** a single press should pause or resume; a double press should skip to the next card.
8. **Siri:** "Start my EarCards review".
9. **Build by voice:** Decks, Build decks by voice: say "new deck", a name, "add card", a question, an answer, "save", then "done". The deck should appear with the card.
10. **Explain deck:** review System Design. Give one full answer, one vague answer, and one wrong answer; they should be graded correct, partial and wrong.

## Tests

The pure logic (grading, SM-2, queue, command parsing) runs on the Mac without a simulator:

```sh
./Scripts/logic-tests.sh
```

With an iOS 26+ simulator installed, the same tests also run in Xcode (`EarCardsTests`).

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
