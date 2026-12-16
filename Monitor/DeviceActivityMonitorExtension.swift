import Foundation
import DeviceActivity

/// Runs in the background, woken by iOS at each schedule's start and end.
/// This is what enforces the block even if the app is never opened.
class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    private func scheduleID(_ activity: DeviceActivityName) -> UUID? {
        guard let first = activity.rawValue.split(separator: "|").first else { return nil }
        return UUID(uuidString: String(first))
    }

    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        guard let id = scheduleID(activity) else { return }
        guard let schedule = ScheduleStore.load().first(where: { $0.id == id }) else {
            Shielding.clear(id)
            return
        }
        Shielding.apply(schedule)
        Shielding.setGuard(true)
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        guard let id = scheduleID(activity) else { return }
        Shielding.clear(id)
        Shielding.refreshGuard(ScheduleStore.load(), ending: id)
    }
}
