import SwiftUI
import UIKit

struct PeriodsView: View {
    @EnvironmentObject private var store: TimeStore
    @State private var offset = 0 // 0 = current pay period, -1 = last week, ...
    @State private var copied = false

    private var periodStart: Date {
        PayCalendar.addDays(7 * offset, to: PayCalendar.periodStart(containing: Date()))
    }

    var body: some View {
        NavigationStack {
            let s = store.summary(periodStart: periodStart)
            List {
                Section {
                    HStack {
                        Button {
                            offset -= 1
                        } label: {
                            Image(systemName: "chevron.left").font(.title3.bold())
                        }
                        .buttonStyle(.borderless)

                        Spacer()
                        VStack(spacing: 2) {
                            Text(Fmt.range(s.start, s.lastDay)).font(.headline)
                            Text(offset == 0 ? "Current pay period (Sun–Sat)" : "Sun–Sat pay period")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()

                        Button {
                            offset += 1
                        } label: {
                            Image(systemName: "chevron.right").font(.title3.bold())
                        }
                        .buttonStyle(.borderless)
                    }
                }

                Section("Totals") {
                    LabeledContent("Worked", value: "\(Fmt.hours(s.workedHours)) h")
                    LabeledContent("Regular", value: "\(Fmt.hours(s.regularHours)) h · \(Fmt.currency(s.regularPay))")
                    LabeledContent("Overtime", value: "\(Fmt.hours(s.overtimeHours)) h · \(Fmt.currency(s.overtimePay))")
                    if s.holidayHours > 0 {
                        LabeledContent("Holiday", value: "\(Fmt.hours(s.holidayHours)) h · \(Fmt.currency(s.holidayPay))")
                    }
                    LabeledContent("Standby", value: "\(Fmt.hours(s.standbyHours)) h")
                    LabeledContent("Gross Pay") {
                        Text(Fmt.currency(s.grossPay)).bold().foregroundStyle(.blue)
                    }
                    if s.settings.deductionPercent > 0 {
                        LabeledContent("Est. Take-Home", value: Fmt.currency(s.estimatedTakeHome))
                    }
                }

                Section {
                    Button {
                        AppRouter.shared.timesheet = TimesheetRequest(periodStart: periodStart)
                    } label: {
                        Label("Make Timesheet", systemImage: "doc.richtext")
                    }
                    Button {
                        UIPasteboard.general.string = store.hoursListText(periodStart: periodStart)
                        copied = true
                    } label: {
                        Label(copied ? "Copied!" : "Copy Hours List",
                              systemImage: copied ? "checkmark.circle.fill" : "doc.on.doc")
                    }
                    ShareLink(item: store.hoursListText(periodStart: periodStart)) {
                        Label("Share Hours List", systemImage: "square.and.arrow.up")
                    }
                } footer: {
                    Text("Make Timesheet fills in the form for this week. The hours list is each day's times, ready to paste.")
                }

                Section("Days") {
                    ForEach(PayCalendar.days(inPeriodStarting: periodStart), id: \.self) { day in
                        NavigationLink {
                            DayEditView(day: day)
                        } label: {
                            DayRow(day: day)
                        }
                    }
                }
            }
            .navigationTitle("Pay Periods")
            .onChange(of: offset) { _, _ in copied = false }
            .toolbar {
                if offset != 0 {
                    Button("This Week") { offset = 0 }
                }
            }
        }
    }
}

struct DayRow: View {
    @EnvironmentObject private var store: TimeStore
    let day: Date

    var body: some View {
        let worked = store.workedHours(on: day)
        let info = store.dayInfo(for: day)
        let isToday = PayCalendar.calendar.isDateInToday(day)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(day.formatted(.dateTime.weekday(.wide)))
                    .fontWeight(isToday ? .bold : .regular)
                Text(Fmt.shortDay(day)).foregroundStyle(.secondary)
                Spacer()
                Text(worked > 0 ? "\(Fmt.hours(worked)) h" : "Off")
                    .monospacedDigit()
                    .foregroundStyle(worked > 0 ? Color.primary : Color.secondary)
            }
            if info.holidayHours > 0 {
                Text("Holiday \(Fmt.hours(info.holidayHours)) h")
                    .font(.caption)
                    .foregroundStyle(.teal)
            }
            if info.standbyHours > 0 {
                Text("Standby \(Fmt.hours(info.standbyHours)) h")
                    .font(.caption)
                    .foregroundStyle(.purple)
            }
            if !info.note.isEmpty {
                Text(info.note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

struct DayEditView: View {
    @EnvironmentObject private var store: TimeStore
    let day: Date

    @State private var editingShift: Shift?
    @State private var standby: Double = 0
    @State private var holiday: Double = 0
    @State private var note: String = ""
    @State private var loaded = false

    var body: some View {
        let shifts = store.shifts(on: day)
        Form {
            Section {
                if shifts.isEmpty {
                    Text("No shifts").foregroundStyle(.secondary)
                }
                ForEach(shifts) { shift in
                    Button {
                        editingShift = shift
                    } label: {
                        HStack {
                            Text("\(Fmt.time(shift.start)) – \(shift.end.map { Fmt.time($0) } ?? "Now")")
                            Spacer()
                            Text("\(Fmt.hours(store.reported(shift).hours())) h").monospacedDigit()
                        }
                    }
                    .foregroundStyle(.primary)
                }
                .onDelete { offsets in
                    for i in offsets { store.delete(shifts[i]) }
                }
                Button {
                    editingShift = defaultNewShift()
                } label: {
                    Label("Add Shift", systemImage: "plus")
                }
            } header: {
                Text("Shifts")
            } footer: {
                Text("Tap a shift to change its times. Swipe left to delete. Hours and the timesheet use the rounding set in Settings.")
            }

            Section("Standby") {
                Stepper(value: $standby, in: 0...24, step: 0.25) {
                    Text("\(Fmt.hours(standby)) hours").monospacedDigit()
                }
                HStack {
                    Button("2 hrs") { standby = 2 }
                    Button("9 hrs") { standby = 9 }
                    Button("Clear") { standby = 0 }
                }
                .buttonStyle(.bordered)
            }

            Section {
                Stepper(value: $holiday, in: 0...24, step: 0.25) {
                    Text("\(Fmt.hours(holiday)) hours").monospacedDigit()
                }
                HStack {
                    Button("8 hrs") { holiday = 8 }
                    Button("Clear") { holiday = 0 }
                }
                .buttonStyle(.bordered)
            } header: {
                Text("Holiday Pay")
            } footer: {
                Text("Added to the day's total on the timesheet and paid at your regular rate. A day with only holiday pay shows HOLIDAY on the timesheet.")
            }

            Section("Note") {
                TextField("Job details, work order…", text: $note, axis: .vertical)
            }

            Section {
                LabeledContent("Worked", value: "\(Fmt.hours(store.workedHours(on: day))) h")
            }
        }
        .navigationTitle(Fmt.dayTitle(day))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !loaded else { return }
            let info = store.dayInfo(for: day)
            standby = info.standbyHours
            holiday = info.holidayHours
            note = info.note
            loaded = true
        }
        .onChange(of: standby) { _, newValue in
            if loaded { store.setStandby(hours: newValue, on: day) }
        }
        .onChange(of: holiday) { _, newValue in
            if loaded { store.setHoliday(hours: newValue, on: day) }
        }
        .onChange(of: note) { _, newValue in
            if loaded { store.setNote(newValue, on: day) }
        }
        .sheet(item: $editingShift) { shift in
            ShiftEditor(shift: shift)
        }
    }

    private func defaultNewShift() -> Shift {
        let cal = PayCalendar.calendar
        let start = cal.date(bySettingHour: 8, minute: 0, second: 0, of: day) ?? day
        let end = cal.date(bySettingHour: 17, minute: 0, second: 0, of: day) ?? day
        return Shift(start: start, end: end)
    }
}

struct ShiftEditor: View {
    @EnvironmentObject private var store: TimeStore
    @Environment(\.dismiss) private var dismiss

    @State private var start: Date
    @State private var end: Date
    @State private var stillClockedIn: Bool
    private let original: Shift

    init(shift: Shift) {
        original = shift
        _start = State(initialValue: shift.start)
        _end = State(initialValue: shift.end ?? Date())
        _stillClockedIn = State(initialValue: shift.end == nil)
    }

    private var isExisting: Bool { store.contains(original) }
    private var canBeOpen: Bool { store.openShift == nil || store.openShift?.id == original.id }
    private var isValid: Bool { stillClockedIn || end > start }
    private var hours: Double {
        stillClockedIn ? max(0, Date().timeIntervalSince(start)) / 3600 : max(0, end.timeIntervalSince(start)) / 3600
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Clock In", selection: $start)
                    if canBeOpen {
                        Toggle("Still clocked in", isOn: $stillClockedIn)
                    }
                    if !stillClockedIn {
                        DatePicker("Clock Out", selection: $end)
                    }
                } footer: {
                    if !isValid {
                        Text("Clock Out must be after Clock In.").foregroundStyle(.red)
                    }
                }

                Section {
                    LabeledContent("Hours", value: Fmt.hours(hours))
                }

                if isExisting {
                    Section {
                        Button("Delete Shift", role: .destructive) {
                            store.delete(original)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(isExisting ? "Edit Shift" : "New Shift")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var updated = original
                        updated.start = start
                        updated.end = (stillClockedIn && canBeOpen) ? nil : end
                        store.upsert(updated)
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
        }
    }
}
