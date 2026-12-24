import Foundation

enum AlarmSound: String, CaseIterable, Codable, Identifiable {
    case standard = "Default", radar = "Radar", beacon = "Beacon", chime = "Chime", bell = "Bell"
    var id: String { rawValue }
    var filename: String { rawValue + ".wav" }
    var url: URL? { Bundle.main.url(forResource: rawValue, withExtension: "wav") }
}

enum AlarmStatus: String {
    case scheduled = "Scheduled", disabled = "Disabled", pending = "Permission needed"
    case expired = "Expired", failed = "Schedule failed", checking = "Checking"
    case active = "Ringing or snoozed", legacy = "Local notification", confirm = "Enable to schedule"
    var scheduled: Bool { self == .scheduled || self == .legacy || self == .active }
}

struct AlarmModel: Identifiable, Hashable, Codable {
    var id = UUID()
    var date: Date
    var note = ""
    var sound: AlarmSound = .standard
    var isEnabled = true
    var confirmed = true

    static func initialDate(now: Date = .now, calendar: Calendar = .current) -> Date {
        (calendar.dateInterval(of: .minute, for: now)?.start ?? now).addingTimeInterval(3600)
    }

    func copy(now: Date = .now, calendar: Calendar = .current) -> Self {
        var draft = self
        draft.id = UUID()
        draft.confirmed = true
        draft.isEnabled = true
        draft.date = calendar.date(byAdding: .day, value: 1, to: max(date, now)) ?? Self.initialDate(now: now)
        return draft
    }
}

enum QuickDate: String, CaseIterable {
    case tomorrow = "Tomorrow", weekend = "Next Saturday", monday = "Next Monday"
    case week = "+7 days", month = "+30 days"

    func date(from now: Date, time: Date, calendar: Calendar = .current) -> Date? {
        let days: Int
        switch self {
        case .tomorrow: days = 1
        case .week: days = 7
        case .month: days = 30
        case .weekend, .monday:
            let weekday = self == .weekend ? 7 : 2
            days = (weekday - calendar.component(.weekday, from: now) + 6) % 7 + 1
        }
        guard let day = calendar.date(byAdding: .day, value: days, to: now) else { return nil }
        let hour = calendar.component(.hour, from: time)
        let minute = calendar.component(.minute, from: time)
        guard let result = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day,
                                         matchingPolicy: .strict, repeatedTimePolicy: .first),
              calendar.isDate(result, inSameDayAs: day) else { return nil }
        return result
    }
}
