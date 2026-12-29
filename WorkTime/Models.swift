import Foundation

/// One clocked-in stretch of work. `end == nil` means still clocked in.
struct Shift: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var start: Date
    var end: Date?

    func hours(asOf now: Date = Date()) -> Double {
        let stop = end ?? now
        return max(0, stop.timeIntervalSince(start)) / 3600
    }
}

/// How clock times are rounded for hours, pay and the timesheet.
/// The saved punches are never changed.
enum RoundingMode: String, Codable, CaseIterable, Identifiable {
    case off
    case nearestQuarter
    case upQuarter

    var id: String { rawValue }

    var label: String {
        switch self {
        case .off: return "Off (exact minutes)"
        case .nearestQuarter: return "Nearest 15 min"
        case .upQuarter: return "Always up to next 15 min"
        }
    }

    func apply(_ date: Date) -> Date {
        // Drop seconds first, so 8:00:20 counts as 8:00.
        let minute = (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60
        let q: Double = 15 * 60
        switch self {
        case .off:
            return Date(timeIntervalSinceReferenceDate: minute)
        case .nearestQuarter:
            // 1–7 minutes past rounds down, 8–14 rounds up.
            return Date(timeIntervalSinceReferenceDate: (minute / q).rounded() * q)
        case .upQuarter:
            return Date(timeIntervalSinceReferenceDate: (minute / q).rounded(.up) * q)
        }
    }
}

extension Shift {
    func rounded(_ mode: RoundingMode) -> Shift {
        var s = self
        s.start = mode.apply(start)
        if let end { s.end = max(s.start, mode.apply(end)) }
        return s
    }
}

/// Per-day extras: standby hours and a note.
struct DayInfo: Codable, Hashable {
    var standbyHours: Double = 0
    var holidayHours: Double = 0
    var note: String = ""

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        standbyHours = try c.decodeIfPresent(Double.self, forKey: .standbyHours) ?? 0
        holidayHours = try c.decodeIfPresent(Double.self, forKey: .holidayHours) ?? 0
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
    }

    var isEmpty: Bool { standbyHours == 0 && holidayHours == 0 && note.isEmpty }
}

struct PaySettings: Codable, Hashable {
    var hourlyRate: Double = 25
    var overtimeAfterHours: Double = 40
    var overtimeMultiplier: Double = 1.5
    /// Optional rough withholding estimate (taxes etc.), 0–100.
    var deductionPercent: Double = 0
    var rounding: RoundingMode = .nearestQuarter

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hourlyRate = try c.decodeIfPresent(Double.self, forKey: .hourlyRate) ?? 25
        overtimeAfterHours = try c.decodeIfPresent(Double.self, forKey: .overtimeAfterHours) ?? 40
        overtimeMultiplier = try c.decodeIfPresent(Double.self, forKey: .overtimeMultiplier) ?? 1.5
        deductionPercent = try c.decodeIfPresent(Double.self, forKey: .deductionPercent) ?? 0
        rounding = try c.decodeIfPresent(RoundingMode.self, forKey: .rounding) ?? .nearestQuarter
    }
}

struct AppData: Codable {
    var shifts: [Shift] = []
    /// Keyed by "yyyy-MM-dd".
    var days: [String: DayInfo] = [:]
    var settings = PaySettings()

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        shifts = try c.decodeIfPresent([Shift].self, forKey: .shifts) ?? []
        days = try c.decodeIfPresent([String: DayInfo].self, forKey: .days) ?? [:]
        settings = try c.decodeIfPresent(PaySettings.self, forKey: .settings) ?? PaySettings()
    }
}

struct PeriodSummary {
    var start: Date
    var lastDay: Date
    var workedHours: Double
    var standbyHours: Double
    var holidayHours: Double
    var regularHours: Double
    var overtimeHours: Double
    var regularPay: Double
    var overtimePay: Double
    var holidayPay: Double
    var grossPay: Double
    var estimatedTakeHome: Double
    var settings: PaySettings
}

/// Pay periods run Sunday through Saturday.
enum PayCalendar {
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 1 // Sunday
        c.timeZone = .current
        return c
    }

    static func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    /// The Sunday (at midnight) that starts the pay period containing `date`.
    static func periodStart(containing date: Date) -> Date {
        let cal = calendar
        let day = cal.startOfDay(for: date)
        let weekday = cal.component(.weekday, from: day) // 1 = Sunday ... 7 = Saturday
        return cal.date(byAdding: .day, value: -(weekday - 1), to: day)!
    }

    static func addDays(_ n: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: n, to: date)!
    }

    static func days(inPeriodStarting start: Date) -> [Date] {
        (0..<7).map { addDays($0, to: start) }
    }

    static func dayKey(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
}

enum Fmt {
    static func time(_ d: Date) -> String {
        d.formatted(date: .omitted, time: .shortened)
    }

    static func hours(_ h: Double) -> String {
        String(format: "%.2f", h)
    }

    /// "9", "9.5", "9.25" — the style used on the paper timesheet.
    static func trimmed(_ h: Double) -> String {
        var t = String(format: "%.2f", (h * 100).rounded() / 100)
        while t.hasSuffix("0") { t.removeLast() }
        if t.hasSuffix(".") { t.removeLast() }
        return t
    }

    static func currency(_ v: Double) -> String {
        v.formatted(.currency(code: "USD"))
    }

    /// "8 hours 30 minutes" — reads naturally when Siri speaks it.
    static func spoken(_ h: Double) -> String {
        let totalMinutes = Int((h * 60).rounded())
        let hh = totalMinutes / 60
        let mm = totalMinutes % 60
        var parts: [String] = []
        if hh > 0 { parts.append("\(hh) \(hh == 1 ? "hour" : "hours")") }
        if mm > 0 { parts.append("\(mm) \(mm == 1 ? "minute" : "minutes")") }
        return parts.isEmpty ? "0 hours" : parts.joined(separator: " ")
    }

    static func timer(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }

    private static func posix(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.calendar = PayCalendar.calendar
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = format
        return f
    }

    /// Plain-ASCII time ("7:30 AM") so it pastes cleanly into web forms.
    static func plainTime(_ d: Date) -> String { posix("h:mm a").string(from: d) }
    /// "Mon 12/22"
    static func listDay(_ d: Date) -> String { posix("EEE M/d").string(from: d) }
    /// "Sun 12/21/2026"
    static func listDate(_ d: Date) -> String { posix("EEE M/d/yyyy").string(from: d) }

    static func dayTitle(_ d: Date) -> String {
        d.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }

    static func shortDay(_ d: Date) -> String {
        d.formatted(.dateTime.month(.abbreviated).day())
    }

    static func range(_ start: Date, _ lastDay: Date) -> String {
        "\(shortDay(start)) – \(shortDay(lastDay)), \(lastDay.formatted(.dateTime.year()))"
    }
}
