import Foundation
import UserNotifications

enum Reminders {
    static let id = "sthira.daily.practice"

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// Schedules (or removes) the daily practice reminder at "HH:mm".
    static func schedule(on: Bool, time: String) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard on else { return }
        let parts = time.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return }
        let content = UNMutableNotificationContent()
        content.title = T("app")
        content.body = T("reminder_toast")
        content.sound = .default
        var dc = DateComponents(); dc.hour = parts[0]; dc.minute = parts[1]
        let trigger = UNCalendarNotificationTrigger(dateMatching: dc, repeats: true)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}
