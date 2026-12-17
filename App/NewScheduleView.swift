import SwiftUI
import FamilyControls

struct NewScheduleView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var selection = FamilyActivitySelection()
    @State private var weekdays: Set<Int> = [2, 3, 4, 5, 6]
    @State private var start = Format.date(hour: 9, minute: 0)
    @State private var end = Format.date(hour: 17, minute: 0)
    @State private var hardLock = false
    @State private var lockedUntil = NewScheduleView.defaultLock()

    @State private var showingPicker = false
    @State private var confirming = false
    @State private var errorMessage: String?

    /// A week from now, or the last moment this copy of the app can honour if that is sooner.
    private static func defaultLock() -> Date {
        let week = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()
        guard let limit = BuildExpiry.retireDate else { return week }
        return min(week, limit)
    }

    /// The dates a hard lock may end on. Nil when this copy of the app is too close to expiring to offer one.
    private var lockRange: ClosedRange<Date>? {
        let now = Date()
        guard let limit = BuildExpiry.retireDate else { return now...Date.distantFuture }
        return limit > now.addingTimeInterval(60 * 60) ? now...limit : nil
    }

    private func minutes(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    private var draft: BlockSchedule {
        BlockSchedule(
            name: name.trimmingCharacters(in: .whitespaces).isEmpty ? "Block" : name,
            selection: selection,
            weekdays: weekdays,
            startMinutes: minutes(start),
            endMinutes: minutes(end),
            lockedUntil: hardLock ? lockedUntil : nil
        )
    }

    private var problem: String? { model.problem(with: draft) }

    private var confirmText: String {
        var parts = ["While this block is running you will not be able to stop it, delete it, or delete any app. The date and time stay automatic for as long as the schedule exists."]
        if draft.isActive(at: Date()) {
            parts.append("It starts IMMEDIATELY and runs until \(Format.time(draft.endMinutes)).")
        }
        if hardLock {
            parts.append("It cannot be deleted at all until \(Format.day(lockedUntil)). Until then you also cannot delete any app on this phone, even between blocks.")
        }
        return parts.joined(separator: " ")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name (e.g. Work hours)", text: $name)
                    Button {
                        showingPicker = true
                    } label: {
                        HStack {
                            Text("Apps to block")
                            Spacer()
                            Text("\(draft.itemCount) chosen").foregroundStyle(.secondary)
                        }
                    }
                }

                Section("When") {
                    HStack {
                        ForEach(Format.weekdayOrder, id: \.self) { day in
                            let on = weekdays.contains(day)
                            Text(Calendar.current.veryShortWeekdaySymbols[day - 1])
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity, minHeight: 34)
                                .background(on ? Color.accentColor : Color.secondary.opacity(0.15))
                                .foregroundStyle(on ? Color.white : Color.primary)
                                .clipShape(Circle())
                                .onTapGesture {
                                    if on { weekdays.remove(day) } else { weekdays.insert(day) }
                                }
                        }
                    }
                    DatePicker("From", selection: $start, displayedComponents: .hourAndMinute)
                    DatePicker("Until", selection: $end, displayedComponents: .hourAndMinute)
                    if draft.isOvernight && draft.durationMinutes > 0 {
                        Text("Runs overnight into the next day.").font(.caption).foregroundStyle(.secondary)
                    }
                }

                Section {
                    if let lockRange {
                        Toggle("Hard lock", isOn: $hardLock)
                        if hardLock {
                            DatePicker("Locked until", selection: $lockedUntil, in: lockRange)
                        }
                    } else {
                        Text("Hard lock isn't available because this copy of Hardlock is about to expire. Install it again from the Mac first.")
                            .foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("Without hard lock you can delete the schedule between blocks. With it, the schedule stays until the date you pick, and no app on the phone can be deleted until then.")
                }

                if let problem {
                    Section { Text(problem).foregroundStyle(.red) }
                }
            }
            .navigationTitle("New schedule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { confirming = true }.disabled(problem != nil)
                }
            }
            .familyActivityPicker(isPresented: $showingPicker, selection: $selection)
            .alert("No way back", isPresented: $confirming) {
                Button("Lock it in", role: .destructive) { save() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(confirmText)
            }
            .alert("Couldn't save", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func save() {
        do {
            try model.add(draft)
            dismiss()
        } catch let error as AppModel.SaveError {
            errorMessage = error.message
        } catch {
            errorMessage = "iOS refused the schedule (\(error.localizedDescription))."
        }
    }
}
