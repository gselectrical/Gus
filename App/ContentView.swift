import SwiftUI

enum Format {
    /// Monday-first weekday order, as Calendar weekday numbers.
    static let weekdayOrder = [2, 3, 4, 5, 6, 7, 1]

    static func date(hour: Int, minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
    }

    static func time(_ minutes: Int) -> String {
        date(hour: minutes / 60, minute: minutes % 60).formatted(date: .omitted, time: .shortened)
    }

    static func day(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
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
        if model.hasAuthorized {
            scheduleList
        } else {
            onboarding
        }
    }

    /// A new copy only gets a new life once the old one has fully lapsed.
    private static var renewalAdvice: String {
        guard let from = BuildExpiry.renewableFrom else { return "" }
        return "Installing it again from the Mac only helps from \(Format.day(from)); before then nothing changes."
    }

    private var onboarding: some View {
        VStack(spacing: 20) {
            Image(systemName: "lock.shield.fill").font(.system(size: 64)).foregroundStyle(.tint)
            Text("Hardlock").font(.largeTitle.bold())
            Text("Blocks the apps you choose on a schedule. Once a block starts there is no button to stop it.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("Allow Screen Time access") {
                Task { await model.requestAccess() }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            if let error = model.accessError {
                Text(error)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.red)
            }
        }
        .padding(32)
    }

    private var scheduleList: some View {
        NavigationStack {
            List {
                if BuildExpiry.isRetired(at: model.now) {
                    Section {
                        Label("This copy of Hardlock is at the end of its life, so it has stopped blocking. \(Self.renewalAdvice)",
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(.red)
                    }
                }
                if model.access == .denied {
                    Section {
                        Label("Screen Time access is switched off, so nothing is being blocked.",
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(.red)
                        Button("Turn it back on") {
                            Task { await model.requestAccess() }
                        }
                        Text("If that does nothing, switch Hardlock back on in Settings under Screen Time, then tap the button again to confirm.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else if let error = model.accessError {
                    Section {
                        Text("Couldn't check Screen Time access. \(error)")
                            .font(.subheadline)
                        Button("Try again") {
                            Task { await model.requestAccess() }
                        }
                    }
                }
                Section {
                    if model.schedules.isEmpty {
                        Text("No schedules yet. Tap + to add one.").foregroundStyle(.secondary)
                    }
                    ForEach(model.schedules) { schedule in
                        ScheduleRow(schedule: schedule, now: model.now, isVoid: model.isVoid(schedule))
                            .swipeActions {
                                if model.canDelete(schedule) {
                                    Button("Delete", role: .destructive) { pendingDelete = schedule }
                                }
                            }
                    }
                } footer: {
                    if let retire = BuildExpiry.retireDate, !BuildExpiry.isRetired(at: model.now) {
                        Text("This copy of Hardlock stops blocking on \(Format.day(retire)), the first time the phone is used after that. Open Hardlock that day to be sure. \(Self.renewalAdvice)")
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
    let isVoid: Bool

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
            if isVoid {
                Label("Screen Time access was switched off after this was made, so it no longer blocks anything. Delete it and add it again.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            } else if let until = schedule.lockedUntil, schedule.isLocked(at: now) {
                Label("Can't be deleted until \(Format.day(until))", systemImage: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private var status: some View {
        if isVoid {
            Text("Not working").font(.caption.bold()).foregroundStyle(.red)
        } else if BuildExpiry.isRetired(at: now) {
            Text("Stopped").font(.caption.bold()).foregroundStyle(.red)
        } else if schedule.isActive(at: now) {
            Label("Blocking until \(Format.time(schedule.endMinutes))", systemImage: "lock.fill")
                .font(.caption.bold())
                .foregroundStyle(.red)
        } else {
            Text("Waiting").font(.caption).foregroundStyle(.secondary)
        }
    }
}
