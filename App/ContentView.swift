import SwiftUI

enum Format {
    /// Monday-first weekday order, as Calendar weekday numbers.
    static let weekdayOrder = [2, 3, 4, 5, 6, 7, 1]

    static func time(_ minutes: Int) -> String {
        let date = Calendar.current.date(from: DateComponents(hour: minutes / 60, minute: minutes % 60)) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }

    static func days(_ weekdays: Set<Int>) -> String {
        if weekdays.count == 7 { return "Every day" }
        if weekdays == [2, 3, 4, 5, 6] { return "Weekdays" }
        if weekdays == [1, 7] { return "Weekends" }
        let symbols = Calendar.current.shortWeekdaySymbols
        return weekdayOrder.filter(weekdays.contains).map { symbols[$0 - 1] }.joined(separator: " ")
    }
}

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showingNew = false
    @State private var pendingDelete: BlockSchedule?

    var body: some View {
        if model.authorized {
            scheduleList
        } else {
            onboarding
        }
    }

    private var onboarding: some View {
        VStack(spacing: 20) {
            Image(systemName: "lock.shield.fill").font(.system(size: 64)).foregroundStyle(.tint)
            Text("Hardlock").font(.largeTitle.bold())
            Text("Blocks the apps you choose on a schedule. Once a block starts there is no button to stop it.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("Allow Screen Time access") {
                Task { await model.requestAuthorization() }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(32)
    }

    private var scheduleList: some View {
        NavigationStack {
            List {
                if model.schedules.isEmpty {
                    Text("No schedules yet. Tap + to add one.").foregroundStyle(.secondary)
                }
                ForEach(model.schedules) { schedule in
                    ScheduleRow(schedule: schedule, now: model.now)
                        .swipeActions {
                            if schedule.canDelete(at: model.now) {
                                Button("Delete", role: .destructive) { pendingDelete = schedule }
                            }
                        }
                }
            }
            .navigationTitle("Hardlock")
            .toolbar {
                Button { showingNew = true } label: { Image(systemName: "plus") }
            }
            .sheet(isPresented: $showingNew) { NewScheduleView() }
            .confirmationDialog(
                "Delete this schedule?",
                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    if let pendingDelete { model.delete(pendingDelete) }
                    pendingDelete = nil
                }
            }
        }
    }
}

struct ScheduleRow: View {
    let schedule: BlockSchedule
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(schedule.name).font(.headline)
                Spacer()
                status
            }
            Text("\(Format.days(schedule.weekdays)) · \(Format.time(schedule.startMinutes)) – \(Format.time(schedule.endMinutes))")
                .font(.subheadline)
            Text("\(schedule.itemCount) apps, categories or sites")
                .font(.caption)
                .foregroundStyle(.secondary)
            if let until = schedule.lockedUntil, schedule.isLocked(at: now) {
                Label("Can't be deleted until \(until.formatted(date: .abbreviated, time: .shortened))", systemImage: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private var status: some View {
        if schedule.isActive(at: now) {
            Label("Blocking until \(Format.time(schedule.endMinutes))", systemImage: "lock.fill")
                .font(.caption.bold())
                .foregroundStyle(.red)
        } else {
            Text("Waiting").font(.caption).foregroundStyle(.secondary)
        }
    }
}
