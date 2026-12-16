import Combine
import FamilyControls
import Foundation

@MainActor
final class AppModel: ObservableObject {
    enum Access { case unknown, approved, denied }

    @Published private(set) var schedules = ScheduleStore.load()
    /// Screen Time access has been granted at least once. Decides onboarding vs. the schedule list.
    @Published private(set) var hasAuthorized = ScheduleStore.hasAuthorized
    /// What iOS says about access right now. Unknown until a request has finished in this launch.
    @Published private(set) var access: Access = .unknown
    @Published private(set) var accessError: String?
    @Published private(set) var accessLostAt = ScheduleStore.accessLostAt
    @Published private(set) var now = Date()

    private var watcher: AnyCancellable?
    private var started = false

    /// Called once when the first screen appears.
    func start() async {
        guard !started else { return }
        started = true
        watcher = AuthorizationCenter.shared.$authorizationStatus
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in
                Task { @MainActor in self?.statusChanged(status) }
            }
        // iOS reports "not determined" on every launch until asked again; asking is silent once approved.
        if hasAuthorized { await requestAccess() }
    }

    func requestAccess() async {
        accessError = nil
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        } catch {
            accessError = Self.explain(error)
        }
        statusChanged(AuthorizationCenter.shared.authorizationStatus)
        sync()
    }

    private func statusChanged(_ status: AuthorizationStatus) {
        switch status {
        case .notDetermined:
            // Always the value at launch, so it proves nothing either way.
            break
        case .denied:
            access = .denied
            if hasAuthorized {
                // Apple voids every app choice made before access was removed.
                let lost = Date()
                accessLostAt = lost
                ScheduleStore.accessLostAt = lost
            }
        default:
            access = .approved
            if !hasAuthorized {
                hasAuthorized = true
                ScheduleStore.hasAuthorized = true
            }
        }
    }

    private static func explain(_ error: Error) -> String {
        guard let known = error as? FamilyControlsError else { return error.localizedDescription }
        switch known {
        case .networkError:
            return "The phone needs an internet connection to turn Screen Time access on."
        case .authenticationMethodUnavailable:
            return "Set a passcode on this phone first, then try again."
        case .invalidAccountType:
            return "Sign in to iCloud on this phone first, then try again."
        case .restricted:
            return "A restriction on this phone is stopping apps from using Screen Time."
        case .authorizationCanceled:
            return "Screen Time access wasn't allowed."
        default:
            return error.localizedDescription
        }
    }

    /// A schedule made before Screen Time access was switched off: its app choices no longer work.
    func isVoid(_ schedule: BlockSchedule) -> Bool {
        guard let accessLostAt else { return false }
        return schedule.createdAt < accessLostAt
    }

    func canDelete(_ schedule: BlockSchedule) -> Bool {
        schedule.canDelete(at: Date()) || isVoid(schedule)
    }

    func add(_ schedule: BlockSchedule) throws {
        // Saved first: the extension can be called the instant monitoring starts and must find it.
        schedules.append(schedule)
        ScheduleStore.save(schedules)
        do {
            try Monitoring.start(schedule)
        } catch {
            schedules.removeAll { $0.id == schedule.id }
            ScheduleStore.save(schedules)
            throw error
        }
        sync()
    }

    /// Refuses while the schedule is blocking or locked. There is deliberately no override.
    func delete(_ schedule: BlockSchedule) {
        guard canDelete(schedule) else { return }
        Monitoring.stop(schedule)
        Shielding.clear(schedule.id)
        schedules.removeAll { $0.id == schedule.id }
        ScheduleStore.save(schedules)
        sync()
    }

    /// Full repair: re-registers schedules with iOS and re-asserts what should be blocked right now.
    func sync() {
        guard hasAuthorized else { now = Date(); return }
        Monitoring.ensure(schedules)
        tick()
    }

    /// Light version for the on-screen timer.
    func tick() {
        now = Date()
        guard hasAuthorized else { return }
        Shielding.reconcile(schedules, now: now)
    }
}
