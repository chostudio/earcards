#!/bin/zsh
# Builds and runs Tools/SpeechHarness against EarCards' real speech, command and grading code on
# the Mac. Usage: Scripts/speech-harness.sh transcribe a.wav | cases cases.json | vad a.wav
set -euo pipefail
ROOT="${0:A:h:h}"
WORK="${TMPDIR:-/tmp}/earcards-speech-harness"
mkdir -p "$WORK/Sources/Harness"
find "$WORK/Sources/Harness" -name "*.swift" -delete
cp "$ROOT"/EarCards/Grading/*.swift "$ROOT"/EarCards/SRS/*.swift "$ROOT"/EarCards/Commands/*.swift \
   "$ROOT"/EarCards/Speech/{Transcriber,SpeechAnalyzerTranscriber,LegacySFTranscriber,VoiceActivityDetector}.swift \
   "$ROOT"/EarCards/Audio/BufferConverter.swift "$ROOT"/EarCards/Features/DeckEditor/BuilderReply.swift "$ROOT"/Tools/SpeechHarness/main.swift "$WORK/Sources/Harness/"
cp "$ROOT"/EarCards/Commands/CommandLexicon.json "$WORK/Sources/Harness/"
cat > "$WORK/Package.swift" <<'PKG'
// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "Harness",
    platforms: [.macOS("26.0")],
    targets: [.executableTarget(name: "Harness", resources: [.copy("CommandLexicon.json")])]
)
PKG
cd "$WORK" && swift build -c release 2>&1 | grep -E "error|warning: unre" || true
exec "$WORK/.build/release/Harness" "$@"
