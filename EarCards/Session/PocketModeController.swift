import UIKit

/// Keeps a session usable with the phone in a pocket.
///
/// The idle timer is disabled so the screen never auto-locks, and proximity monitoring is
/// enabled so the display blanks (and ignores touches) when covered, while the app stays in
/// the foreground with the mic and speaker live.
@MainActor
final class PocketModeController {
    func enable() {
        UIApplication.shared.isIdleTimerDisabled = true
        UIDevice.current.isProximityMonitoringEnabled = true
    }

    func disable() {
        UIApplication.shared.isIdleTimerDisabled = false
        UIDevice.current.isProximityMonitoringEnabled = false
    }
}
