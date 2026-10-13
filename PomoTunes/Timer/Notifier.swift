import AppKit
import UserNotifications

/// Phase-change notifications plus a chime. Notifications need the app to run as a real bundle
/// (which it does from Xcode); if the notification center isn't available we still play the sound.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()
    private var asked = false

    private var center: UNUserNotificationCenter? {
        // UNUserNotificationCenter crashes when there's no bundle identifier (e.g. a bare binary).
        guard Bundle.main.bundleIdentifier != nil else { return nil }
        return UNUserNotificationCenter.current()
    }

    func requestAuthorizationIfNeeded() {
        guard !asked, let center else { return }
        asked = true
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func notify(title: String, body: String) {
        NSSound(named: "Glass")?.play()
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = nil // we play our own chime so it also fires when banners are off
        center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    /// Show banners even while the app is "active" (it's a menu bar app, so it often is).
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list])
    }
}
