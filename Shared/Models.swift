import Foundation
import FamilyControls

enum AppConfig {
    /// Must match the App Group in both entitlements files (see project.yml).
    static let appGroup = "group.com.gselectrical.hardlock"
    static let minimumBlockMinutes = 15
}

struct BlockSchedule: Codable, Identifiable, Equatable {
    var id = UUID()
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
    var durationMinutes: Int { (endMinutes - startMinutes + 1440) % 1440 }
    var itemCount: Int {
        selection.applicationTokens.count + selection.categoryTokens.count + selection.webDomainTokens.count
    }

    func isActive(at date: Date, calendar: Calendar = .current) -> Bool {
        let c = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        guard let wd = c.weekday, let h = c.hour, let m = c.minute else { return false }
        let now = h * 60 + m
        if !isOvernight {
            return weekdays.contains(wd) && now >= startMinutes && now < endMinutes
        }
        let yesterday = wd == 1 ? 7 : wd - 1
        return (weekdays.contains(wd) && now >= startMinutes)
            || (weekdays.contains(yesterday) && now < endMinutes)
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

enum ScheduleStore {
    private static let key = "schedules"
    private static var defaults: UserDefaults? { UserDefaults(suiteName: AppConfig.appGroup) }

    static func load() -> [BlockSchedule] {
        guard let data = defaults?.data(forKey: key),
              let list = try? JSONDecoder().decode([BlockSchedule].self, from: data) else { return [] }
        return list
    }

    static func save(_ schedules: [BlockSchedule]) {
        guard let data = try? JSONEncoder().encode(schedules) else { return }
        defaults?.set(data, forKey: key)
    }
}
