import Foundation

/// The one place hours are counted. The app, the timesheet, the widget and the
/// Live Activity all use these, so they can't disagree.
enum HoursRules {
    /// Hours for shifts that START inside `range`, using rounded times.
    /// Standby and holiday hours aren't shifts, so they are never included.
    static func worked(_ shifts: [Shift], startingIn range: Range<Date>,
                       rounding: RoundingMode, now: Date) -> Double {
        shifts
            .filter { range.contains($0.start) }
            .reduce(0) { $0 + $1.rounded(rounding).hours(asOf: now) }
    }

    static func dayRange(_ day: Date) -> Range<Date> {
        let start = PayCalendar.startOfDay(day)
        return start..<PayCalendar.addDays(1, to: start)
    }

    /// Sunday through Saturday.
    static func weekRange(startingOn start: Date) -> Range<Date> {
        start..<PayCalendar.addDays(7, to: start)
    }

    static func split(worked: Double, overtimeAfter limit: Double) -> (regular: Double, overtime: Double, left: Double) {
        (min(worked, limit), max(0, worked - limit), max(0, limit - worked))
    }

    /// The workday of the shift that's still open, or nil when clocked out.
    static func openDay(_ shifts: [Shift], rounding: RoundingMode) -> OpenDay? {
        guard let open = shifts.first(where: { $0.end == nil }) else { return nil }
        let range = dayRange(open.start)
        let first = shifts.filter { range.contains($0.start) }.map(\.start).min() ?? open.start
        let openStart = open.rounded(rounding).start
        let earlier = worked(shifts.filter { $0.end != nil }, startingIn: range, rounding: rounding, now: openStart)
        return OpenDay(firstIn: rounding.apply(first),
                       timerStart: openStart.addingTimeInterval(-earlier * 3600))
    }
}

struct OpenDay: Codable, Hashable {
    /// The day's first clock-in, as it appears on the timesheet.
    var firstIn: Date
    /// A timer counting up from here shows the day's worked time. It equals the
    /// clock-in time, moved earlier by any hours already worked that day, so
    /// breaks aren't counted.
    var timerStart: Date
}

/// What the app hands to the widget. No pay rate or pay amounts.
struct WidgetSnapshot: Codable, Equatable {
    var shifts: [Shift]
    var rounding: RoundingMode
    var overtimeAfterHours: Double

    init(shifts: [Shift], rounding: RoundingMode, overtimeAfterHours: Double) {
        self.shifts = shifts
        self.rounding = rounding
        self.overtimeAfterHours = overtimeAfterHours
    }

    /// Only this week's shifts, plus an open one that began earlier.
    init(data: AppData, now: Date) {
        let week = PayCalendar.periodStart(containing: now)
        self.init(shifts: data.shifts.filter { $0.start >= week || $0.end == nil },
                  rounding: data.settings.rounding,
                  overtimeAfterHours: data.settings.overtimeAfterHours)
    }

    func status(at date: Date) -> WeekStatus {
        // Count an open shift up to the last quarter hour, so the widget shows
        // the same kind of numbers as the timesheet (31.25, not 31.27).
        let quarter: Double = 15 * 60
        let asOf = Date(timeIntervalSinceReferenceDate:
            (date.timeIntervalSinceReferenceDate / quarter).rounded(.down) * quarter)
        let week = HoursRules.weekRange(startingOn: PayCalendar.periodStart(containing: date))
        let worked = HoursRules.worked(shifts, startingIn: week, rounding: rounding, now: asOf)
        let parts = HoursRules.split(worked: worked, overtimeAfter: overtimeAfterHours)
        return WeekStatus(clockedIn: shifts.contains { $0.end == nil },
                          worked: worked, overtime: parts.overtime, left: parts.left)
    }
}

struct WeekStatus: Equatable {
    var clockedIn: Bool
    var worked: Double
    var overtime: Double
    var left: Double
}
