import Combine
import FamilyControls
import Foundation

@MainActor
final class AppModel: ObservableObject {
    enum Access { case unknown, approved, denied }

    struct SaveError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    @Published private(set) var schedules = ScheduleStore.load()
    /// Screen Time access has been granted at least once. Decides onboarding vs. the schedule list.
    @Published private(set) var hasAuthorized = ScheduleStore.hasAuthorized
    /// What is known about access in this launch. Unknown until a request has finished.
    @Published private(set) var access: Access = .unknown
    /// Why the last request for access failed, if it did.
    @Published private(set) var accessError: String?
    @Published private(set) var accessLostAt = ScheduleStore.accessLostAt
    @Published private(set) var now = Date()

    private var watcher: AnyCancellable?
    private var started = false
    private var requesting = false

    /// Called once when the first screen appears.
    func start() async {
        guard !started else { return }
        started = true
        watcher = AuthorizationCenter.shared.$authorizationStatus
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in
                // Only a switch-off is taken from here. Approval is taken from a finished request,
                // because this value is "not determined" at every launch and can go stale.
                guard status == .denied else { return }
                Task { @MainActor in self?.markDenied() }
            }
        await checkAccess()
    }

    /// Run at launch and whenever the app comes back from the background, since access can be
    /// switched off in Settings while the app isn't looking.
    func checkAccess() async {
        // Once iOS has said access is off, asking again is left to the button, so the system prompt
        // doesn't reappear every time the app comes forward. A fresh launch still asks once.
        if hasAuthorized && access != .denied {
            await requestAccess()
        } else {
            sync()
        }
    }

    /// Asks iOS for Screen Time access. Silent when access is already granted.
    func requestAccess() async {
        guard !requesting else { return }
        requesting = true
        defer { requesting = false }
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            if access == .denied && hasAuthorized {
                // Access was off until this moment, so anything saved before now holds dead app choices.
                let restored = Date()
                accessLostAt = restored
                ScheduleStore.accessLostAt = restored
            }
            access = .approved
            accessError = nil
            if !hasAuthorized {
                hasAuthorized = true
                ScheduleStore.hasAuthorized = true
            }
        } catch FamilyControlsError.authorizationCanceled {
            // iOS only shows its prompt when access isn't already granted, so a declined prompt means access is off.
            markDenied()
            accessError = "Screen Time access wasn't allowed."
        } catch {
            // Anything else (no signal, no passcode...) proves nothing about access, so nothing is unlocked.
            accessError = Self.explain(error)
        }
        sync()
    }

    private func markDenied() {
        access = .denied
        guard hasAuthorized else { return }
        // Apple voids every app choice made before access was removed.
        let lost = Date()
        accessLostAt = lost
        ScheduleStore.accessLostAt = lost
    }

    private static func explain(_ error: Error) -> String {
        guard let known = error as? FamilyControlsError else { return error.localizedDescription }
        switch known {
        case .networkError:
            return "The phone needs an internet connection to check Screen Time access."
        case .authenticationMethodUnavailable:
            return "Set a passcode on this phone first, then try again."
        case .invalidAccountType:
            return "Sign in to iCloud on this phone first, then try again."
        case .restricted:
            return "A restriction on this phone is stopping apps from using Screen Time."
        default:
            return error.localizedDescription
        }
    }

    /// A schedule made before iOS reported Screen Time access as off: its app choices no longer work.
    func isVoid(_ schedule: BlockSchedule) -> Bool {
        guard let accessLostAt else { return false }
        return schedule.createdAt < accessLostAt
    }

    func canDelete(_ schedule: BlockSchedule) -> Bool {
        schedule.canDelete(at: Date()) || isVoid(schedule)
    }

    /// Why this schedule can't be saved, or nil if it can. The form shows it and add() enforces it.
    func problem(with draft: BlockSchedule) -> String? {
        if draft.itemCount == 0 { return "Choose at least one app to block." }
        if draft.weekdays.isEmpty { return "Choose at least one day." }
        if draft.durationMinutes < AppConfig.minimumBlockMinutes {
            return "A block must last at least \(AppConfig.minimumBlockMinutes) minutes."
        }
        // iOS's allowance is shared by every schedule, so count them all together.
        var apps = draft.selection.applicationTokens
        var sites = draft.selection.webDomainTokens
        for s in schedules {
            apps.formUnion(s.selection.applicationTokens)
            sites.formUnion(s.selection.webDomainTokens)
        }
        if apps.count > AppConfig.maximumTokens {
            return "iOS can block at most \(AppConfig.maximumTokens) individually chosen apps across all your schedules. Tick whole categories instead."
        }
        if sites.count > AppConfig.maximumTokens {
            return "iOS can block at most \(AppConfig.maximumTokens) individually chosen websites across all your schedules."
        }
        if let lock = draft.lockedUntil, let limit = BuildExpiry.retireDate, lock > limit {
            return "Hard lock can't run past \(limit.formatted(date: .abbreviated, time: .shortened)), when this copy of Hardlock expires."
        }
        return nil
    }

    func add(_ draft: BlockSchedule) throws {
        if let problem = problem(with: draft) { throw SaveError(message: problem) }
        let used = Set(schedules.map(\.slot))
        guard let slot = (0..<AppConfig.storeSlots).first(where: { !used.contains($0) }),
              Monitoring.hasRoom(for: draft) else {
            throw SaveError(message: "There isn't room for this schedule. iOS allows 18 schedule slots: an every-day schedule uses one, any other uses one per chosen day.")
        }
        var schedule = draft
        schedule.slot = slot
        schedule.createdAt = Date()
        Shielding.clear(slot: slot)
        do {
            // Registered before it is saved: if iOS refuses part-way, the extension never saw the
            // schedule, so nothing can be left blocked by a schedule that doesn't exist.
            try Monitoring.start(schedule)
        } catch {
            Shielding.clear(slot: slot)
            throw error
        }
        schedules.append(schedule)
        ScheduleStore.save(schedules)
        sync()
        // The extension may have just run with the list from before the save; reassert shortly after.
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            self?.tick()
        }
    }

    /// Refuses while the schedule is blocking or locked. There is deliberately no override.
    func delete(_ schedule: BlockSchedule) {
        guard canDelete(schedule) else { return }
        // Removed from the list first, so a callback caused by stopping can't put its shield back.
        schedules.removeAll { $0.id == schedule.id }
        ScheduleStore.save(schedules)
        Monitoring.stop(schedule)
        Shielding.clear(slot: schedule.slot)
        sync()
    }

    /// Full repair: re-registers schedules with iOS and re-asserts what should be blocked right now.
    func sync() {
        guard hasAuthorized else { now = Date(); return }
        Monitoring.ensure(schedules)
        Shielding.sweep(keeping: schedules)
        tick()
    }

    /// Light version for the on-screen timer.
    func tick() {
        now = Date()
        guard hasAuthorized else { return }
        Shielding.reconcile(schedules, now: now)
    }
}
