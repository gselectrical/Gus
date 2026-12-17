import Foundation
import FamilyControls

enum AppConfig {
    /// Must match the App Group in both entitlements (see project.yml).
    static let appGroup = "group.com.gselectrical.hardlock"
    static let minimumBlockMinutes = 15
    /// Apple: "Your app can shield up to 50 application tokens at once". That is across every schedule together.
    static let maximumTokens = 50
    /// iOS monitors at most 20 activities per app. Two of them are Hardlock's own heartbeats.
    static let maximumActivities = 20
    /// Each schedule keeps its shield in one of a fixed pool of settings stores, so none is ever left behind.
    static let storeSlots = 18
}

struct BlockSchedule: Codable, Identifiable, Equatable {
    var id = UUID()
    var createdAt = Date()
    /// Which pooled settings store holds this schedule's shield. Assigned when the schedule is saved.
    var slot = 0
    var name: String
    var selection = FamilyActivitySelection()
    /// Calendar weekdays the block STARTS on: 1 = Sunday ... 7 = Saturday.
    var weekdays: Set<Int>
    /// Minutes after midnight.
    var startMinutes: Int
    var endMinutes: Int
    /// Until this date the schedule cannot be deleted, even between blocks.
    var lockedUntil: Date?

    var isOvernight: Bool { endMinutes <= startMinutes }
    var durationMinutes: Int { ScheduleMath.durationMinutes(start: startMinutes, end: endMinutes) }
    var itemCount: Int {
        selection.applicationTokens.count + selection.categoryTokens.count + selection.webDomainTokens.count
    }

    func isActive(at date: Date, calendar: Calendar = .current) -> Bool {
        ScheduleMath.isActive(weekdays: weekdays, start: startMinutes, end: endMinutes, at: date, calendar: calendar)
    }

    func isLocked(at date: Date) -> Bool {
        guard let lockedUntil else { return false }
        return lockedUntil > date
    }

    /// The only rule that matters: no changes while blocking or while locked.
    func canDelete(at date: Date) -> Bool {
        !isActive(at: date) && !isLocked(at: date)
    }
}

/// Everything the app and the monitor extension share, kept in the App Group.
enum ScheduleStore {
    private static let schedulesKey = "schedules"
    private static let authorizedKey = "hasAuthorized"
    private static let accessLostKey = "accessLostAt"
    private static var defaults: UserDefaults? { UserDefaults(suiteName: AppConfig.appGroup) }

    static func load() -> [BlockSchedule] {
        guard let data = defaults?.data(forKey: schedulesKey),
              let list = try? JSONDecoder().decode([BlockSchedule].self, from: data) else { return [] }
        return list
    }

    static func save(_ schedules: [BlockSchedule]) {
        guard let data = try? JSONEncoder().encode(schedules) else { return }
        defaults?.set(data, forKey: schedulesKey)
    }

    /// True once Screen Time access has been granted at least once.
    static var hasAuthorized: Bool {
        get { defaults?.bool(forKey: authorizedKey) ?? false }
        set { defaults?.set(newValue, forKey: authorizedKey) }
    }

    /// Last time iOS itself reported Screen Time access as off. App choices made before then are void.
    static var accessLostAt: Date? {
        get { defaults?.object(forKey: accessLostKey) as? Date }
        set { defaults?.set(newValue, forKey: accessLostKey) }
    }
}
