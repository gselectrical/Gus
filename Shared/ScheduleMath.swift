import Foundation

/// The clock arithmetic behind every schedule, kept free of Apple's Screen Time types so it can be tested on its own.
enum ScheduleMath {
    /// - weekdays: Calendar weekdays the block STARTS on (1 = Sunday ... 7 = Saturday).
    /// - start/end: minutes after midnight. An end at or before the start means the block runs into the next day.
    static func isActive(weekdays: Set<Int>, start: Int, end: Int, at date: Date, calendar: Calendar = .current) -> Bool {
        let c = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        guard let wd = c.weekday, let h = c.hour, let m = c.minute else { return false }
        let now = h * 60 + m
        if end > start {
            return weekdays.contains(wd) && now >= start && now < end
        }
        let yesterday = wd == 1 ? 7 : wd - 1
        return (weekdays.contains(wd) && now >= start)
            || (weekdays.contains(yesterday) && now < end)
    }

    static func durationMinutes(start: Int, end: Int) -> Int {
        (end - start + 1440) % 1440
    }
}
