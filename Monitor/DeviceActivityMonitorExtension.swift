import Foundation
import DeviceActivity

/// Runs in the background, woken by iOS at each schedule's start and end (and twice a day by the heartbeat).
/// This is what enforces the block even if the app is never opened.
///
/// Every callback does the same thing: work out from the saved schedules and the clock what should be
/// blocked right now, and make it so. iOS only delivers callbacks while the phone is in use, so they can
/// arrive late or bunched together; because nothing here depends on which callback arrived, that is harmless.
class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    private func scheduleID(_ activity: DeviceActivityName) -> UUID? {
        guard let first = activity.rawValue.split(separator: "|").first else { return nil }
        return UUID(uuidString: String(first))
    }

    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        Shielding.reconcile(ScheduleStore.load(), starting: scheduleID(activity))
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        Shielding.reconcile(ScheduleStore.load(), ending: scheduleID(activity))
    }
}
