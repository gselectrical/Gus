import Foundation
import ManagedSettings

/// Applies and removes the actual restrictions. Used by both the app and the monitor extension.
enum Shielding {
    private static func store(for id: UUID) -> ManagedSettingsStore {
        ManagedSettingsStore(named: ManagedSettingsStore.Name(id.uuidString))
    }

    private static var guardStore: ManagedSettingsStore {
        ManagedSettingsStore(named: ManagedSettingsStore.Name("guard"))
    }

    static func apply(_ schedule: BlockSchedule) {
        let s = store(for: schedule.id)
        let sel = schedule.selection
        s.shield.applications = sel.applicationTokens.isEmpty ? nil : sel.applicationTokens
        s.shield.webDomains = sel.webDomainTokens.isEmpty ? nil : sel.webDomainTokens
        if sel.categoryTokens.isEmpty {
            s.shield.applicationCategories = nil
            s.shield.webDomainCategories = nil
        } else {
            s.shield.applicationCategories = .specific(sel.categoryTokens)
            s.shield.webDomainCategories = .specific(sel.categoryTokens)
        }
    }

    static func clear(_ id: UUID) {
        store(for: id).clearAllSettings()
    }

    /// While on: apps (including this one) cannot be deleted and the clock cannot be changed.
    static func setGuard(_ on: Bool) {
        if on {
            guardStore.application.denyAppRemoval = true
            guardStore.dateAndTime.requireAutomaticDateAndTime = true
        } else {
            guardStore.clearAllSettings()
        }
    }

    /// Guard is needed while any schedule is blocking or locked.
    /// `ending` is a schedule whose block is finishing right now and should not count as active.
    static func refreshGuard(_ schedules: [BlockSchedule], now: Date = Date(), ending: UUID? = nil) {
        let needed = schedules.contains { s in
            s.isLocked(at: now) || (s.id != ending && s.isActive(at: now))
        }
        setGuard(needed)
    }
}
