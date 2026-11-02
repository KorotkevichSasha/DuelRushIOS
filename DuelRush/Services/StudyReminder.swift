import Foundation
import UserNotifications

@MainActor
enum StudyReminder {
    static let preference = "duelrush.studyReminder.enabled"
    private static let prefix = "duelrush.study."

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
        let calendar = Calendar.current
        // Opening the app counts as today's practice. Never remind again on the same day.
        for offset in 1...7 {
            guard let date = calendar.date(byAdding: .day, value: offset, to: now) else { continue }
            var parts = calendar.dateComponents([.year, .month, .day], from: date)
            parts.hour = 22; parts.minute = 0
            let content = UNMutableNotificationContent()
            content.title = L10n.text("Сохрани свою серию 🔥")
            content.body = L10n.text("Несколько минут английского — и ещё один шаг к победе.")
            content.sound = .default
            let request = UNNotificationRequest(identifier: prefix + "\(offset)", content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
            try? await center.add(request)
        }
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: (1...7).map { prefix + "\($0)" })
    }
}
