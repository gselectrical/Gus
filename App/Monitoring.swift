import Foundation
import DeviceActivity

/// Registers schedules with iOS so the monitor extension is woken at start/end.
enum Monitoring {
    private static let center = DeviceActivityCenter()

    /// A twice-daily wake-up with no block attached. It lets the extension release an expired hard lock
    /// and repair anything iOS missed, without the app being opened. Uses one of iOS's 20 slots.
    private static let heartbeat = DeviceActivityName("heartbeat")
    private static let heartbeatSchedule = DeviceActivitySchedule(
        intervalStart: DateComponents(hour: 4, minute: 0),
        intervalEnd: DateComponents(hour: 16, minute: 0),
        repeats: true
    )

    /// Every-day schedules use one activity; otherwise one per weekday.
    private static func slots(for s: BlockSchedule) -> [Int] {
        s.weekdays.count == 7 ? [0] : s.weekdays.sorted()
    }

    private static func name(_ s: BlockSchedule, _ slot: Int) -> DeviceActivityName {
        DeviceActivityName("\(s.id.uuidString)|\(slot)")
    }

    private static func interval(_ s: BlockSchedule, _ slot: Int) -> DeviceActivitySchedule {
        var begin = DateComponents(hour: s.startMinutes / 60, minute: s.startMinutes % 60)
        var end = DateComponents(hour: s.endMinutes / 60, minute: s.endMinutes % 60)
        if slot != 0 {
            begin.weekday = slot
            end.weekday = s.isOvernight ? (slot % 7) + 1 : slot
        }
        return DeviceActivitySchedule(intervalStart: begin, intervalEnd: end, repeats: true)
    }

    /// Whether iOS has room left to register this schedule, counting the heartbeat.
    static func hasRoom(for s: BlockSchedule) -> Bool {
        let registered = Set(center.activities.map(\.rawValue))
        let heartbeatCost = registered.contains(heartbeat.rawValue) ? 0 : 1
        return registered.count + heartbeatCost + slots(for: s).count <= AppConfig.maximumActivities
    }

    static func start(_ s: BlockSchedule) throws {
        do {
            for slot in slots(for: s) {
                try center.startMonitoring(name(s, slot), during: interval(s, slot))
            }
        } catch {
            stop(s)
            throw error
        }
    }

    static func stop(_ s: BlockSchedule) {
        center.stopMonitoring(slots(for: s).map { name(s, $0) })
    }

    /// Re-registers anything iOS has dropped and keeps the heartbeat in step with whether schedules exist.
    static func ensure(_ schedules: [BlockSchedule]) {
        let registered = Set(center.activities.map(\.rawValue))
        for s in schedules {
            for slot in slots(for: s) where !registered.contains(name(s, slot).rawValue) {
                try? center.startMonitoring(name(s, slot), during: interval(s, slot))
            }
        }
        if schedules.isEmpty {
            if registered.contains(heartbeat.rawValue) { center.stopMonitoring([heartbeat]) }
        } else if !registered.contains(heartbeat.rawValue) {
            try? center.startMonitoring(heartbeat, during: heartbeatSchedule)
        }
    }
}
