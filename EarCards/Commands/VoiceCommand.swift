import Foundation

/// Everything the user can say to control a session instead of answering.
enum VoiceCommand: String, CaseIterable, Codable, Sendable {
    case next
    case back
    case replay
    case loopOn
    case loopOff
    case slower
    case faster
    case reveal
    case markHard
    case markEasy
    case pause
    case resume
    case stop
    case remaining
    case help
}
