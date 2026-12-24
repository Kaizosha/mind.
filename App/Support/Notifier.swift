import Foundation
import UserNotifications

/// Tells the person, when mind is not on screen, that their answer is ready.
enum Notifier {
    static func isAllowed() async -> Bool {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
    }

    /// Asks the person for permission. Only ever called from a switch they turned on themselves.
    static func ask() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func post(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body.clipped(to: 300)
        content.sound = .default
        let request = UNNotificationRequest(identifier: "mind.answer", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
