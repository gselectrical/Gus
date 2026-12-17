import Foundation
import DeviceActivity

/// Runs in the background, woken by iOS at each schedule's start and end, and by the heartbeats whenever
/// the phone is used in a new half of the day.
/// This is what enforces the block even if the app is never opened.
///
/// Every callback does the same thing: work out from the saved schedules and the clock what should be
/// blocked right now, and make it so. iOS only delivers callbacks while the phone is in use, so they can
/// arrive late or bunched together; because nothing here depends on which callback arrived, that is harmless.
class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        Shielding.reconcile(ScheduleStore.load())
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        Shielding.reconcile(ScheduleStore.load())
    }
}
