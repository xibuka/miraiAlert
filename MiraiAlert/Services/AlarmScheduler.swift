import AlarmKit
import ActivityKit
import SwiftUI
import UserNotifications

enum Permission { case unknown, notDetermined, denied, allowed }

struct ScheduleInventory {
    var scheduled = Set<UUID>()
    var active = Set<UUID>()
    var legacy = Set<UUID>()
    var legacyAllowed = false
    var all: Set<UUID> { scheduled.union(active).union(legacy) }
}

@MainActor
protocol AlarmScheduler {
    func permission() async -> Permission
    func authorize() async throws
    func inventory() async throws -> ScheduleInventory
    func schedule(_ alarm: AlarmModel) async throws
    func cancel(_ id: UUID) throws
}

enum AlarmError: LocalizedError {
    case expired, permission, storage, schedule, invalidData
    var errorDescription: String? {
        switch self {
        case .expired: String(localized: "Select a future time.")
        case .permission: String(localized: "Allow alerts first or save with the switch off.")
        case .storage: String(localized: "Could not save changes. Check available storage and try again.")
        case .schedule: String(localized: "Could not verify alerts. An earlier alert may still ring. Please retry.")
        case .invalidData: String(localized: "Some alarms could not be read. Existing alerts were preserved.")
        }
    }
}

@MainActor
final class NotificationScheduler: AlarmScheduler {
    private let center = UNUserNotificationCenter.current()

    func permission() async -> Permission {
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined { return .notDetermined }
        return settings.authorizationStatus == .authorized && settings.soundSetting == .enabled
            && settings.alertSetting == .enabled ? .allowed : .denied
    }

    func authorize() async throws {
        _ = try await center.requestAuthorization(options: [.alert, .sound])
    }

    func inventory() async throws -> ScheduleInventory {
        let requests = await center.pendingNotificationRequests()
        return ScheduleInventory(scheduled: Set(requests.compactMap { UUID(uuidString: $0.identifier) }))
    }

    static func request(_ alarm: AlarmModel) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Alarm")
        content.body = alarm.note.isEmpty ? String(localized: "Time to wake up!") : alarm.note
        content.sound = alarm.sound.url == nil ? .default : .init(named: .init(alarm.sound.filename))
        content.categoryIdentifier = "ALARM_CATEGORY"
        content.userInfo = ["sound": alarm.sound.rawValue]
        // Bind to an instant, including the second occurrence of a repeated DST hour.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let parts = calendar.dateComponents([.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second], from: alarm.date)
        return UNNotificationRequest(identifier: alarm.id.uuidString, content: content,
                                     trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
    }

    func schedule(_ alarm: AlarmModel) async throws {
        guard alarm.date > .now else { throw AlarmError.expired }
        try await center.add(Self.request(alarm))
    }

    func cancel(_ id: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: [id.uuidString])
    }
}

@available(iOS 26, *)
@MainActor
final class AlarmKitScheduler: AlarmScheduler {
    private let manager = AlarmManager.shared
    private let notifications = NotificationScheduler()

    func permission() async -> Permission {
        switch manager.authorizationState {
        case .authorized: .allowed
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    func authorize() async throws { _ = try await manager.requestAuthorization() }

    func inventory() async throws -> ScheduleInventory {
        var result = ScheduleInventory()
        result.legacy = try await notifications.inventory().scheduled
        if !result.legacy.isEmpty {
            result.legacyAllowed = await notifications.permission() == .allowed
        }
        if manager.authorizationState == .authorized {
            for alarm in try manager.alarms {
                if alarm.state == .scheduled { result.scheduled.insert(alarm.id) }
                else { result.active.insert(alarm.id) }
            }
        }
        return result
    }

    func schedule(_ alarm: AlarmModel) async throws {
        guard alarm.date > .now else { throw AlarmError.expired }
        let title: LocalizedStringResource = alarm.note.isEmpty ? "Alarm" : "\(alarm.note)"
        let snooze = AlarmButton(text: "Snooze 5 min", textColor: .white, systemImageName: "zzz")
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = .init(title: title, secondaryButton: snooze, secondaryButtonBehavior: .countdown)
        } else {
            let stop = AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill")
            alert = .init(title: title, stopButton: stop, secondaryButton: snooze, secondaryButtonBehavior: .countdown)
        }
        let presentation = AlarmPresentation(alert: alert, countdown: .init(title: title))
        let attributes = AlarmAttributes(presentation: presentation, metadata: MiraiMetadata(), tintColor: .orange)
        let config = AlarmManager.AlarmConfiguration(
            countdownDuration: .init(preAlert: nil, postAlert: 300),
            schedule: .fixed(alarm.date), attributes: attributes,
            sound: alarm.sound.url == nil ? .default : .named(alarm.sound.filename))
        _ = try await manager.schedule(id: alarm.id, configuration: config)
        // Remove the iOS 18 request only after AlarmKit accepts the replacement.
        notifications.cancel(alarm.id)
    }

    func cancel(_ id: UUID) throws {
        if manager.authorizationState == .authorized, try manager.alarms.contains(where: { $0.id == id }) {
            try manager.cancel(id: id)
        }
        notifications.cancel(id)
    }
}
