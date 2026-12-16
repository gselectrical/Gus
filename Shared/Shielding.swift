import Foundation
import FamilyControls
import ManagedSettings

/// Applies and removes the actual restrictions. Used by both the app and the monitor extension.
enum Shielding {
    /// Callbacks can arrive a moment early; look this far ahead when one schedule is starting or ending.
    private static let tolerance: TimeInterval = 90

    private static func store(for id: UUID) -> ManagedSettingsStore {
        ManagedSettingsStore(named: ManagedSettingsStore.Name(id.uuidString))
    }

    private static var guardStore: ManagedSettingsStore {
        ManagedSettingsStore(named: ManagedSettingsStore.Name("guard"))
    }

    private static func apply(_ schedule: BlockSchedule) {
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

    /// Brings every restriction in line with the saved schedules and the clock.
    ///
    /// It works from state, not from events, so it is safe to call at any time and from anywhere:
    /// a late, early, repeated or out-of-order callback can never leave a block lifted.
    /// - `starting`: the schedule whose start callback this is (counts as on if it begins within the tolerance).
    /// - `ending`: the schedule whose end callback this is (stays on only if it is still on after the tolerance,
    ///   which is the case when a late end callback arrives after the next day's block has begun).
    static func reconcile(_ schedules: [BlockSchedule], now: Date = Date(), starting: UUID? = nil, ending: UUID? = nil) {
        let soon = now.addingTimeInterval(tolerance)
        var blocking = false
        for s in schedules {
            let on: Bool
            if s.id == ending {
                on = s.isActive(at: soon)
            } else if s.id == starting {
                on = s.isActive(at: now) || s.isActive(at: soon)
            } else {
                on = s.isActive(at: now)
            }
            if on {
                apply(s)
                blocking = true
            } else {
                clear(s.id)
            }
        }

        let g = guardStore
        // The clock stays automatic for as long as any schedule exists, so a block can't be dodged by moving it.
        g.dateAndTime.requireAutomaticDateAndTime = schedules.isEmpty ? nil : true
        // Apps (including this one) can't be deleted while anything is blocking or hard-locked.
        let locked = schedules.contains { $0.isLocked(at: now) }
        g.application.denyAppRemoval = (blocking || locked) ? true : nil
    }
}
