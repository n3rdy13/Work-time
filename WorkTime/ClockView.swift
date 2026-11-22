import SwiftUI
import AppIntents

struct ClockView: View {
    @EnvironmentObject private var store: TimeStore
    @State private var showStandbySheet = false

    var body: some View {
        NavigationStack {
            List {
                statusSection

                Section("Today") {
                    LiveValueRow(title: "Worked", color: .green) { now in
                        "\(Fmt.hours(store.workedHours(on: now, now: now))) h"
                    }
                    LabeledContent("Standby") {
                        Text("\(Fmt.hours(store.dayInfo(for: Date()).standbyHours)) h")
                            .foregroundStyle(.purple)
                            .monospacedDigit()
                    }
                    Button {
                        showStandbySheet = true
                    } label: {
                        Label("Log Standby", systemImage: "antenna.radiowaves.left.and.right")
                    }
                    NavigationLink {
                        DayEditView(day: PayCalendar.startOfDay(Date()))
                    } label: {
                        Label("Edit Today", systemImage: "pencil")
                    }
                }

                Section {
                    LiveValueRow(title: "Worked") { now in
                        "\(Fmt.hours(store.summary(containing: now, now: now).workedHours)) h"
                    }
                    LiveValueRow(title: "Overtime", color: .orange) { now in
                        "\(Fmt.hours(store.summary(containing: now, now: now).overtimeHours)) h"
                    }
                    LiveValueRow(title: "Standby", color: .purple) { now in
                        "\(Fmt.hours(store.summary(containing: now, now: now).standbyHours)) h"
                    }
                    LiveValueRow(title: "Est. Paycheck (gross)", color: .blue) { now in
                        Fmt.currency(store.summary(containing: now, now: now).grossPay)
                    }
                    if store.data.settings.deductionPercent > 0 {
                        LiveValueRow(title: "Est. Take-Home") { now in
                            Fmt.currency(store.summary(containing: now, now: now).estimatedTakeHome)
                        }
                    }
                } header: {
                    let s = store.summary(containing: Date())
                    Text("This Pay Period · \(Fmt.range(s.start, s.lastDay))")
                }

                Section {
                    SiriTipView(intent: ClockInIntent())
                    SiriTipView(intent: WeeklyPaycheckIntent())
                }
            }
            .navigationTitle("Work Time")
            .sheet(isPresented: $showStandbySheet) {
                StandbySheet(day: PayCalendar.startOfDay(Date()))
            }
        }
    }

    private var statusSection: some View {
        Section {
            VStack(spacing: 14) {
                if let open = store.openShift {
                    Label("Clocked In", systemImage: "circle.fill")
                        .font(.headline)
                        .foregroundStyle(.green)
                    Text("Since \(Fmt.time(open.start))")
                        .foregroundStyle(.secondary)
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(Fmt.timer(context.date.timeIntervalSince(open.start)))
                            .font(.system(size: 46, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                } else {
                    Label("Clocked Out", systemImage: "circle")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(context.date.formatted(date: .omitted, time: .standard))
                            .font(.system(size: 46, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                }

                Button {
                    if store.isClockedIn {
                        store.clockOut()
                    } else {
                        store.clockIn()
                    }
                } label: {
                    Text(store.isClockedIn ? "Clock Out" : "Clock In")
                        .font(.title3.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .tint(store.isClockedIn ? .red : .green)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
    }
}

struct StandbySheet: View {
    @EnvironmentObject private var store: TimeStore
    @Environment(\.dismiss) private var dismiss
    let day: Date
    @State private var hours: Double = 2

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $hours, in: 0.25...24, step: 0.25) {
                        Text("\(Fmt.hours(hours)) hours")
                            .monospacedDigit()
                    }
                    HStack {
                        Button("2 hrs") { hours = 2 }
                        Button("9 hrs") { hours = 9 }
                    }
                    .buttonStyle(.bordered)
                } footer: {
                    Text("Adds to standby already logged for \(Fmt.dayTitle(day)) (currently \(Fmt.hours(store.dayInfo(for: day).standbyHours)) h).")
                }
            }
            .navigationTitle("Log Standby")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        store.addStandby(hours: hours, on: day)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
