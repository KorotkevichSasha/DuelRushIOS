import Foundation
import UserNotifications

@MainActor
enum StudyReminder {
    static let preference = "duelrush.studyReminder.enabled"
    static let hourKey = "duelrush.studyReminder.hour"
    static let minuteKey = "duelrush.studyReminder.minute"
    private static let prefix = "duelrush.study."

    static var clock: (hour: Int, minute: Int) {
        let defaults = UserDefaults.standard
        let hour = defaults.object(forKey: hourKey) as? Int ?? 22
        let minute = defaults.object(forKey: minuteKey) as? Int ?? 0
        return StudyReminderPlan.clamped(hour: hour, minute: minute)
    }

    static func enable() async throws -> Bool {
        let allowed = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        UserDefaults.standard.set(allowed, forKey: preference)
        if allowed { await refreshIfEnabled() }
        return allowed
    }

    static func refreshIfEnabled(now: Date = Date()) async {
        guard UserDefaults.standard.bool(forKey: preference) else { return }
        cancel()
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let clock = clock
        let slots = StudyReminderPlan.upcoming(hour: clock.hour, minute: clock.minute, from: now)
        for (index, parts) in slots.enumerated() {
            let content = UNMutableNotificationContent()
            content.title = L10n.text("Сохрани свою серию 🔥")
            content.body = L10n.text("Несколько минут английского — и ещё один шаг к победе.")
            content.sound = .default
            let request = UNNotificationRequest(identifier: prefix + "\(index + 1)", content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
            try? await center.add(request)
        }
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: (1...7).map { prefix + "\($0)" })
    }
}
