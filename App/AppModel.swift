import Foundation
import FamilyControls

@MainActor
final class AppModel: ObservableObject {
    @Published var schedules: [BlockSchedule] = ScheduleStore.load()
    @Published var authorized = AuthorizationCenter.shared.authorizationStatus == .approved
    @Published var now = Date()

    func requestAuthorization() async {
        try? await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        authorized = AuthorizationCenter.shared.authorizationStatus == .approved
        sync()
    }

    func add(_ schedule: BlockSchedule) throws {
        try Monitoring.start(schedule)
        schedules.append(schedule)
        ScheduleStore.save(schedules)
        sync()
    }

    /// Refuses while the schedule is blocking or locked. There is deliberately no override.
    func delete(_ schedule: BlockSchedule) {
        guard schedule.canDelete(at: Date()) else { return }
        Monitoring.stop(schedule)
        Shielding.clear(schedule.id)
        schedules.removeAll { $0.id == schedule.id }
        ScheduleStore.save(schedules)
        sync()
    }

    /// Re-asserts what should be blocked right now. Safe to call any time; only ever
    /// brings the restrictions in line with the saved schedules.
    func sync() {
        now = Date()
        authorized = AuthorizationCenter.shared.authorizationStatus == .approved
        guard authorized else { return }
        for s in schedules {
            if s.isActive(at: now) { Shielding.apply(s) } else { Shielding.clear(s.id) }
        }
        Shielding.refreshGuard(schedules, now: now)
    }
}
