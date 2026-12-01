#!/bin/zsh
# Runs the pure-logic unit tests (grading, SM-2, queue, command parsing) on the Mac with SwiftPM,
# without needing an iOS simulator. Copies the relevant sources into a temporary package.
set -euo pipefail
ROOT="${0:A:h:h}"
WORK="${TMPDIR:-/tmp}/earcards-logic-tests"
rm -rf "$WORK"
mkdir -p "$WORK/Sources/EarCards" "$WORK/Tests/EarCardsTests"

cp "$ROOT"/EarCards/Grading/*.swift "$ROOT"/EarCards/SRS/*.swift \
   "$ROOT"/EarCards/Commands/*.swift "$ROOT"/EarCards/Features/DeckEditor/BuilderReply.swift "$WORK/Sources/EarCards/"
cp "$ROOT"/EarCardsTests/{GraderChainTests,SM2SchedulerTests,ReviewQueueTests,CommandParserTests,VoiceBuilderTests,ExplanationGraderTests}.swift "$WORK/Tests/EarCardsTests/"

cat > "$WORK/Package.swift" <<'PKG'
// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "EarCardsLogic",
    platforms: [.macOS("26.0")],
    targets: [
        .target(name: "EarCards"),
        .testTarget(name: "EarCardsTests", dependencies: ["EarCards"]),
    ]
)
PKG
cd "$WORK" && swift test "$@"
