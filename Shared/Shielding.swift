import Foundation
import FamilyControls
import ManagedSettings

/// Applies and removes the actual restrictions. Used by both the app and the monitor extension.
enum Shielding {
    /// iOS can deliver a callback a fraction of a second before the minute it belongs to. Everything is
    /// judged a few seconds ahead, the same way everywhere, so two callbacks can never disagree.
    private static let lookAhead: TimeInterval = 5

    private static func store(slot: Int) -> ManagedSettingsStore {
        ManagedSettingsStore(named: ManagedSettingsStore.Name("slot-\(slot)"))
    }

    private static var guardStore: ManagedSettingsStore {
        ManagedSettingsStore(named: ManagedSettingsStore.Name("guard"))
    }

    private static func apply(_ schedule: BlockSchedule) {
        let s = store(slot: schedule.slot)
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

    static func clear(slot: Int) {
        store(slot: slot).clearAllSettings()
    }

    /// Lifts every restriction Hardlock can have set.
    static func releaseAll() {
        for slot in 0..<AppConfig.storeSlots { clear(slot: slot) }
        guardStore.clearAllSettings()
    }

    /// Brings every restriction in line with the saved schedules and the clock.
    ///
    /// It works from state, not from events, so it is safe to call at any time and from anywhere:
    /// a late, early, repeated or out-of-order callback can never leave a block lifted or stuck.
    static func reconcile(_ schedules: [BlockSchedule], now: Date = Date()) {
        // This copy is about to stop running; let go while it still can.
        if BuildExpiry.isRetired(at: now) {
            releaseAll()
            return
        }

        let probe = now.addingTimeInterval(lookAhead)
        let active = schedules.filter { $0.isActive(at: probe) }
        let activeSlots = Set(active.map(\.slot))
        // Clear first, so nothing that should be off is holding part of iOS's 50-app allowance.
        for s in schedules where !activeSlots.contains(s.slot) {
            clear(slot: s.slot)
        }
        active.forEach(apply)

        let g = guardStore
        // The clock stays automatic for as long as any schedule exists, so a block can't be dodged by moving it.
        g.dateAndTime.requireAutomaticDateAndTime = schedules.isEmpty ? nil : true
        // Apps (including this one) can't be deleted while anything is blocking or hard-locked.
        let locked = schedules.contains { $0.isLocked(at: now) }
        g.application.denyAppRemoval = (!active.isEmpty || locked) ? true : nil
    }

    /// Clears pooled stores no schedule uses, such as one left by a deleted schedule.
    /// Only the app calls this: it alone writes the schedule list, so it alone knows which stores are spare.
    static func sweep(keeping schedules: [BlockSchedule]) {
        let used = Set(schedules.map(\.slot))
        for slot in 0..<AppConfig.storeSlots where !used.contains(slot) {
            clear(slot: slot)
        }
    }
}
