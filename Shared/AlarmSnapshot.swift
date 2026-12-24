import Foundation
import AlarmKit

struct AlarmSnapshot: Codable, Equatable, Identifiable {
    static let group = "group.blog.wenhan.MiraiAlert"
    static let key = "upcomingAlarms"
    let id: UUID
    let date: Date

    static func store() -> UserDefaults? {
        guard FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil else { return nil }
        return UserDefaults(suiteName: group)
    }

    var url: URL? { URL(string: "mirai-alert://alarm/" + id.uuidString) }
}

@available(iOS 26, *)
struct MiraiMetadata: AlarmMetadata {}
