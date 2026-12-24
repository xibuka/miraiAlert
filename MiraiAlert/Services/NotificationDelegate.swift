import UserNotifications

final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()
    func install() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let action = UNNotificationAction(identifier: "SNOOZE", title: String(localized: "Snooze 5 min"),
                                          options: [.foreground])
        center.setNotificationCategories([.init(identifier: "ALARM_CATEGORY", actions: [action],
                                                  intentIdentifiers: [])])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        guard let id = UUID(uuidString: notification.request.identifier) else { return [.banner, .sound] }
        await AlarmService.shared.receive(id, snooze: false)
        return []
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let id = UUID(uuidString: response.notification.request.identifier) else { return }
        if response.actionIdentifier == "SNOOZE" {
            await AlarmService.shared.receive(id, snooze: true)
        } else {
            await AlarmService.shared.open(id)
        }
    }
}
