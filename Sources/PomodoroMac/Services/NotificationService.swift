import AppKit
import PomodoroCore
import UserNotifications

/// macOS 10.15 Catalina safe notification & completion chime helper.
/// Automatically becomes a safe no-op when running unbundled (e.g. headless CI demo screenshot mode).
final class NotificationService {
    static let shared = NotificationService()

    private var isBundledApp: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    func requestAuthorizationIfNeeded() {
        guard isBundledApp else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func notifyTimerFinished(mode: TimerMode, preferences: NotificationPreferences) {
        if preferences.playSoundOnEnd {
            NSSound(named: NSSound.Name("Glass"))?.play()
        }
        let shouldSend = (mode == .focus && preferences.notifyOnFocusEnd) || (mode != .focus && preferences.notifyOnBreakEnd)
        guard shouldSend, isBundledApp else { return }

        let content = UNMutableNotificationContent()
        if mode == .focus {
            content.title = "Fokus-Session beendet"
            content.body = "Zeit für eine kurze Pause – deine Fokuszeit wurde gespeichert."
        } else {
            content.title = "\(mode.label) vorbei"
            content.body = "Bereit für die nächste Fokusrunde."
        }
        content.sound = preferences.playSoundOnEnd ? .default : nil
        let request = UNNotificationRequest(identifier: "pomodoro.timer.finished", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    func notifyDailyGoalReached(targetHours: Double) {
        guard isBundledApp else { return }
        let content = UNMutableNotificationContent()
        content.title = "Tagesziel erreicht!"
        let formatted = targetHours.truncatingRemainder(dividingBy: 1) == 0
            ? "\(Int(targetHours)) Std."
            : String(format: "%.1f Std.", targetHours).replacingOccurrences(of: ".", with: ",")
        content.body = "Du hast dein heutiges Fokusziel von \(formatted) geschafft."
        content.sound = .default
        let request = UNNotificationRequest(identifier: "pomodoro.daily.goal", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }
}
