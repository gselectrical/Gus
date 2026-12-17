import Foundation
import DeviceActivity

/// Registers schedules with iOS so the monitor extension is woken at start/end.
enum Monitoring {
    private static let center = DeviceActivityCenter()

    /// Two activities with no block attached, one for each half of the day. iOS only wakes the extension
    /// when the phone is used, so between them any use of the phone gives it a chance to release an
    /// expired hard lock, let go before this copy expires, and repair anything iOS missed, without the
    /// app being opened. They use two of iOS's 20 slots.
    private static let heartbeats: [(name: DeviceActivityName, schedule: DeviceActivitySchedule)] = [
        (DeviceActivityName("heartbeat-am"),
         DeviceActivitySchedule(intervalStart: DateComponents(hour: 0, minute: 0),
                                intervalEnd: DateComponents(hour: 12, minute: 0), repeats: true)),
        (DeviceActivityName("heartbeat-pm"),
         DeviceActivitySchedule(intervalStart: DateComponents(hour: 12, minute: 0),
                                intervalEnd: DateComponents(hour: 23, minute: 59), repeats: true)),
    ]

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

    /// Whether iOS has room left to register this schedule, counting any heartbeat not yet registered.
    static func hasRoom(for s: BlockSchedule) -> Bool {
        let registered = Set(center.activities.map(\.rawValue))
        let heartbeatCost = heartbeats.filter { !registered.contains($0.name.rawValue) }.count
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

    /// Re-registers anything iOS has dropped and keeps the heartbeats in step with whether schedules exist.
    static func ensure(_ schedules: [BlockSchedule]) {
        let registered = Set(center.activities.map(\.rawValue))
        for s in schedules {
            for slot in slots(for: s) where !registered.contains(name(s, slot).rawValue) {
                try? center.startMonitoring(name(s, slot), during: interval(s, slot))
            }
        }
        for beat in heartbeats {
            let isRegistered = registered.contains(beat.name.rawValue)
            if schedules.isEmpty {
                if isRegistered { center.stopMonitoring([beat.name]) }
            } else if !isRegistered {
                try? center.startMonitoring(beat.name, during: beat.schedule)
            }
        }
    }
}
