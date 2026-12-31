import AppIntents
import Foundation
import SwiftUI
import UIKit

enum WeekChoice: String, AppEnum {
    case thisWeek
    case lastWeek

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Week"
    static let caseDisplayRepresentations: [WeekChoice: DisplayRepresentation] = [
        .thisWeek: "This Week",
        .lastWeek: "Last Week"
    ]

    var periodStart: Date {
        let current = PayCalendar.periodStart(containing: Date())
        return self == .lastWeek ? PayCalendar.addDays(-7, to: current) : current
    }
}

struct HoursListIntent: AppIntent {
    static let title: LocalizedStringResource = "Copy Hours List"
    static let description = IntentDescription("Copies each day's clock-in and clock-out times for a Sunday–Saturday week so you can paste them anywhere.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Week", default: .thisWeek)
    var week: WeekChoice

    static var parameterSummary: some ParameterSummary {
        Summary("Copy hours list for \(\.$week)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog & ShowsSnippetView {
        let start = week.periodStart
        let text = TimeStore.shared.hoursListText(periodStart: start)
        UIPasteboard.general.string = text
        let msg = "I copied your hours for \(Fmt.shortDay(start)) through \(Fmt.shortDay(PayCalendar.addDays(6, to: start))). Paste them wherever you need."
        return .result(value: text, dialog: "\(msg)", view: HoursListSnippet(text: text))
    }
}

struct MakeTimesheetIntent: AppIntent {
    static let title: LocalizedStringResource = "Make Timesheet"
    static let description = IntentDescription("Opens the filled-in timesheet for a week so you can print, share, or save it.")
    static let openAppWhenRun: Bool = true

    @Parameter(title: "Week")
    var week: WeekChoice?

    static var parameterSummary: some ParameterSummary {
        Summary("Make timesheet for \(\.$week)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        // No week given: Saturday means this week, any other day means last week.
        let start = week?.periodStart ?? TimesheetRenderer.defaultPeriodStart()
        AppRouter.shared.timesheet = TimesheetRequest(periodStart: start)
        return .result()
    }
}

struct HoursListSnippet: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(.footnote, design: .monospaced))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
    }
}

// LiveActivityIntent lets Siri start the Live Activity while the app is closed.
struct ClockInIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Clock In"
    static let description = IntentDescription("Starts a shift right now.")
    static let openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = TimeStore.shared
        if let open = store.openShift {
            let msg = "You're already clocked in. You started at \(Fmt.time(open.start))."
            return .result(dialog: "\(msg)")
        }
        let now = Date()
        store.clockIn(at: now)
        await ShiftActivity.shared.finish()
        let msg = "You're clocked in at \(Fmt.time(now))."
        return .result(dialog: "\(msg)")
    }
}

struct ClockOutIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Clock Out"
    static let description = IntentDescription("Ends your current shift.")
    static let openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = TimeStore.shared
        let now = Date()
        guard let closed = store.clockOut(at: now) else {
            return .result(dialog: "You're not clocked in right now.")
        }
        await ShiftActivity.shared.finish()
        let today = store.workedHours(on: now, now: now)
        var msg = "You're clocked out at \(Fmt.time(now)). You worked \(Fmt.spoken(today)) today."
        if !PayCalendar.calendar.isDate(closed.start, inSameDayAs: now) {
            msg = "You're clocked out at \(Fmt.time(now)). That shift started on a different day, \(Fmt.dayTitle(closed.start)) at \(Fmt.time(closed.start)), so check it in the app."
        }
        return .result(dialog: "\(msg)")
    }
}

struct LogStandbyIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Standby Time"
    static let description = IntentDescription("Adds standby hours to today.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Hours", requestValueDialog: IntentDialog("How many hours of standby?"))
    var hours: Double

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$hours) hours of standby today")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard hours > 0, hours <= 24 else {
            throw $hours.needsValueError(IntentDialog("Please give a number of hours between 0 and 24."))
        }
        let store = TimeStore.shared
        let now = Date()
        store.addStandby(hours: hours, on: now)
        let total = store.dayInfo(for: now).standbyHours
        let msg = "Logged \(Fmt.spoken(hours)) of standby. Today's standby total is \(Fmt.spoken(total))."
        return .result(dialog: "\(msg)")
    }
}

struct WeeklyPaycheckIntent: AppIntent {
    static let title: LocalizedStringResource = "This Week's Paycheck"
    static let description = IntentDescription("Tells you your estimated pay for the current Sunday–Saturday pay period.")
    static let openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = TimeStore.shared
        let s = store.summary(containing: Date())

        var msg = "So far this week your paycheck is \(Fmt.currency(s.grossPay)) before taxes, for \(Fmt.spoken(s.workedHours)) worked"
        if s.overtimeHours > 0 {
            msg += ", including \(Fmt.spoken(s.overtimeHours)) of overtime"
        }
        if s.holidayHours > 0 {
            msg += ", plus \(Fmt.spoken(s.holidayHours)) of holiday pay"
        }
        msg += "."
        if s.settings.deductionPercent > 0 {
            msg += " After deductions, that's about \(Fmt.currency(s.estimatedTakeHome))."
        }
        if store.isClockedIn {
            msg += " That counts your current shift up to now."
        }
        return .result(dialog: "\(msg)")
    }
}

struct WorkTimeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ClockInIntent(),
            phrases: [
                "Clock me in with \(.applicationName)",
                "Clock in with \(.applicationName)",
                "Clock in on \(.applicationName)",
                "\(.applicationName) clock in",
                "Start my shift in \(.applicationName)"
            ],
            shortTitle: "Clock In",
            systemImageName: "play.circle.fill"
        )
        AppShortcut(
            intent: ClockOutIntent(),
            phrases: [
                "Clock me out with \(.applicationName)",
                "Clock out with \(.applicationName)",
                "Clock out on \(.applicationName)",
                "\(.applicationName) clock out",
                "End my shift in \(.applicationName)"
            ],
            shortTitle: "Clock Out",
            systemImageName: "stop.circle.fill"
        )
        AppShortcut(
            intent: LogStandbyIntent(),
            phrases: [
                "Log standby with \(.applicationName)",
                "Log standby time in \(.applicationName)",
                "Add standby in \(.applicationName)",
                "\(.applicationName) standby"
            ],
            shortTitle: "Log Standby",
            systemImageName: "antenna.radiowaves.left.and.right"
        )
        AppShortcut(
            intent: WeeklyPaycheckIntent(),
            phrases: [
                "What's my paycheck in \(.applicationName)",
                "What's my paycheck this week in \(.applicationName)",
                "How much did I make this week in \(.applicationName)",
                "\(.applicationName) paycheck"
            ],
            shortTitle: "This Week's Pay",
            systemImageName: "dollarsign.circle.fill"
        )
        AppShortcut(
            intent: HoursListIntent(),
            phrases: [
                "Copy my hours in \(.applicationName)",
                "Copy my hours for \(\.$week) in \(.applicationName)",
                "Give me my hours list in \(.applicationName)",
                "Give me my hours for \(\.$week) in \(.applicationName)",
                "\(.applicationName) hours list"
            ],
            shortTitle: "Copy Hours List",
            systemImageName: "doc.on.doc.fill"
        )
        AppShortcut(
            intent: MakeTimesheetIntent(),
            phrases: [
                "Make my timesheet in \(.applicationName)",
                "Make my timesheet for \(\.$week) in \(.applicationName)",
                "Show my timesheet in \(.applicationName)",
                "\(.applicationName) timesheet"
            ],
            shortTitle: "Make Timesheet",
            systemImageName: "doc.richtext.fill"
        )
    }

    static let shortcutTileColor: ShortcutTileColor = .blue
}
