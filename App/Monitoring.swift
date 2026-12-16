import Foundation
import DeviceActivity

/// Registers schedules with iOS so the monitor extension is woken at start/end.
enum Monitoring {
    private static let center = DeviceActivityCenter()

    /// Every-day schedules use one activity; otherwise one per weekday. iOS allows 20 in total.
    private static func slots(for s: BlockSchedule) -> [Int] {
        s.weekdays.count == 7 ? [0] : s.weekdays.sorted()
    }

    private static func name(_ s: BlockSchedule, _ slot: Int) -> DeviceActivityName {
        DeviceActivityName("\(s.id.uuidString)|\(slot)")
    }

    static func start(_ s: BlockSchedule) throws {
        do {
            for slot in slots(for: s) {
                var begin = DateComponents(hour: s.startMinutes / 60, minute: s.startMinutes % 60)
                var end = DateComponents(hour: s.endMinutes / 60, minute: s.endMinutes % 60)
                if slot != 0 {
                    begin.weekday = slot
                    end.weekday = s.isOvernight ? (slot % 7) + 1 : slot
                }
                let schedule = DeviceActivitySchedule(intervalStart: begin, intervalEnd: end, repeats: true)
                try center.startMonitoring(name(s, slot), during: schedule)
            }
        } catch {
            stop(s)
            throw error
        }
    }

    static func stop(_ s: BlockSchedule) {
        center.stopMonitoring(slots(for: s).map { name(s, $0) })
    }
}
