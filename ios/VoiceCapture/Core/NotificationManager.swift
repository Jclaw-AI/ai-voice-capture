import Foundation
import UserNotifications

/// Local notifications (e.g. reminders extracted from recordings).
final class NotificationManager {
    static let shared = NotificationManager()
    private init() {}

    private(set) var authorized = false

    /// Requests notification permission (call once at app launch).
    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            self.authorized = granted
        }
    }

    /// Posts an immediate local notification. The same identifier replaces the previous one (dedup).
    func notify(title: String, body: String, identifier: String = UUID().uuidString) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            // nil trigger = deliver immediately
            let req = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
            center.add(req)
        }
    }
}
