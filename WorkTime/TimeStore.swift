import Foundation
import WidgetKit

/// Single source of truth for the app and the Siri intents (they run in the same process).
@MainActor
final class TimeStore: ObservableObject {
    static let shared = TimeStore()

    @Published private(set) var data = AppData()

    private let fileURL: URL

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("worktime.json")
        load()
    }

    // MARK: - Persistence

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let raw = try Data(contentsOf: fileURL)
            data = try Self.decoder.decode(AppData.self, from: raw)
        } catch {
            // Never silently lose data: keep a copy of the unreadable file before starting fresh.
            let backup = fileURL.deletingLastPathComponent()
                .appendingPathComponent("worktime-unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.copyItem(at: fileURL, to: backup)
        }
    }

    private func save() {
        do {
            let raw = try Self.encoder.encode(data)
            try raw.write(to: fileURL, options: .atomic)
        } catch {
            print("WorkTime save failed: \(error)")
        }
        updateDisplays()
    }

    /// Passes the current state to the widget and Live Activity. The saved hours
    /// stay in the app's own file; the widget only gets a copy of this week.
    func updateDisplays(refresh: Bool = false) {
        let snapshot = WidgetSnapshot(data: data, now: Date())
        if SharedGroup.isAvailable, SharedGroup.snapshot != snapshot {
            SharedGroup.snapshot = snapshot
            WidgetCenter.shared.reloadAllTimelines()
        }
        ShiftActivity.shared.sync(refresh: refresh)
    }

    /// Writes a copy of all data to a temp file for sharing/backups.
    func exportFileURL() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("WorkTime-Backup-\(PayCalendar.dayKey(Date())).json")
        if let raw = try? Self.encoder.encode(data) {
            try? raw.write(to: url, options: .atomic)
        }
        return url
    }

    func importBackup(from url: URL) throws {
        let raw = try Data(contentsOf: url)
        data = try Self.decoder.decode(AppData.self, from: raw)
        save()
    }

    // MARK: - Clock

    var openShift: Shift? { data.shifts.first { $0.end == nil } }
    var isClockedIn: Bool { openShift != nil }

    /// Returns false if already clocked in.
    @discardableResult
    func clockIn(at date: Date = Date()) -> Bool {
        guard openShift == nil else { return false }
        data.shifts.append(Shift(start: date, end: nil))
        save()
        return true
    }

    /// Returns the shift that was closed, or nil if not clocked in.
    @discardableResult
    func clockOut(at date: Date = Date()) -> Shift? {
        guard let idx = data.shifts.firstIndex(where: { $0.end == nil }) else { return nil }
        data.shifts[idx].end = max(date, data.shifts[idx].start)
        let closed = data.shifts[idx]
        save()
        return closed
    }

    // MARK: - Shifts

    func shifts(on day: Date) -> [Shift] {
        let start = PayCalendar.startOfDay(day)
        let end = PayCalendar.addDays(1, to: start)
        return data.shifts
            .filter { $0.start >= start && $0.start < end }
            .sorted { $0.start < $1.start }
    }

    /// A shift as it's reported: times rounded per Settings.
    func reported(_ shift: Shift) -> Shift {
        shift.rounded(data.settings.rounding)
    }

    func workedHours(on day: Date, now: Date = Date()) -> Double {
        HoursRules.worked(data.shifts, startingIn: HoursRules.dayRange(day),
                          rounding: data.settings.rounding, now: now)
    }

    func contains(_ shift: Shift) -> Bool {
        data.shifts.contains { $0.id == shift.id }
    }

    func upsert(_ shift: Shift) {
        if let idx = data.shifts.firstIndex(where: { $0.id == shift.id }) {
            data.shifts[idx] = shift
        } else {
            data.shifts.append(shift)
        }
        save()
    }

    func delete(_ shift: Shift) {
        data.shifts.removeAll { $0.id == shift.id }
        save()
    }

    // MARK: - Day info (standby + notes)

    func dayInfo(for day: Date) -> DayInfo {
        data.days[PayCalendar.dayKey(day)] ?? DayInfo()
    }

    private func updateDay(_ day: Date, _ change: (inout DayInfo) -> Void) {
        let key = PayCalendar.dayKey(day)
        var info = data.days[key] ?? DayInfo()
        change(&info)
        data.days[key] = info.isEmpty ? nil : info
        save()
    }

    func addStandby(hours: Double, on day: Date = Date()) {
        updateDay(day) { $0.standbyHours = max(0, $0.standbyHours + hours) }
    }

    func setStandby(hours: Double, on day: Date) {
        updateDay(day) { $0.standbyHours = max(0, hours) }
    }

    func setHoliday(hours: Double, on day: Date) {
        updateDay(day) { $0.holidayHours = max(0, hours) }
    }

    func setNote(_ note: String, on day: Date) {
        updateDay(day) { $0.note = note }
    }

    // MARK: - Settings

    func updateSettings(_ settings: PaySettings) {
        data.settings = settings
        save()
    }

    // MARK: - Copyable hours list

    /// One line per day with clock-in/out times, for pasting into a chat or online form.
    func hoursListText(periodStart start: Date, now: Date = Date()) -> String {
        let days = PayCalendar.days(inPeriodStarting: start)
        var lines = ["Hours for \(Fmt.listDate(days[0])) - \(Fmt.listDate(days[6]))"]
        var totalWorked = 0.0
        var totalStandby = 0.0

        for day in days {
            let dayShifts = shifts(on: day).map { reported($0) }
            let standby = dayInfo(for: day).standbyHours
            let worked = dayShifts.reduce(0) { $0 + $1.hours(asOf: now) }
            totalWorked += worked
            totalStandby += standby

            var line = "\(Fmt.listDay(day)): "
            if dayShifts.isEmpty {
                line += "Off"
            } else {
                let ranges = dayShifts.map { shift -> String in
                    let endText: String
                    if let end = shift.end {
                        let nextDay = !PayCalendar.calendar.isDate(end, inSameDayAs: shift.start)
                        endText = Fmt.plainTime(end) + (nextDay ? " (next day)" : "")
                    } else {
                        endText = "still clocked in"
                    }
                    return "\(Fmt.plainTime(shift.start)) - \(endText)"
                }
                line += ranges.joined(separator: ", ")
                line += " (\(Fmt.hours(worked)) hrs)"
            }
            let holiday = dayInfo(for: day).holidayHours
            if holiday > 0 {
                line += " | Holiday \(Fmt.hours(holiday)) hrs"
            }
            if standby > 0 {
                line += " | Standby \(Fmt.hours(standby)) hrs"
            }
            lines.append(line)
        }

        lines.append("Total worked: \(Fmt.hours(totalWorked)) hrs")
        if totalStandby > 0 {
            lines.append("Total standby: \(Fmt.hours(totalStandby)) hrs")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Pay period math

    func summary(containing date: Date, now: Date = Date()) -> PeriodSummary {
        summary(periodStart: PayCalendar.periodStart(containing: date), now: now)
    }

    /// Worked hours = clocked shifts that start inside the Sun–Sat period.
    /// Standby is tracked separately and is not part of pay or overtime.
    func summary(periodStart start: Date, now: Date = Date()) -> PeriodSummary {
        let worked = HoursRules.worked(data.shifts, startingIn: HoursRules.weekRange(startingOn: start),
                                       rounding: data.settings.rounding, now: now)
        let standby = PayCalendar.days(inPeriodStarting: start)
            .reduce(0) { $0 + dayInfo(for: $1).standbyHours }
        let holiday = PayCalendar.days(inPeriodStarting: start)
            .reduce(0) { $0 + dayInfo(for: $1).holidayHours }

        let s = data.settings
        let (regular, overtime, _) = HoursRules.split(worked: worked, overtimeAfter: s.overtimeAfterHours)
        let regularPay = regular * s.hourlyRate
        let overtimePay = overtime * s.hourlyRate * s.overtimeMultiplier
        // Holiday hours are paid at the regular rate and don't count toward overtime.
        let holidayPay = holiday * s.hourlyRate
        let gross = regularPay + overtimePay + holidayPay
        let takeHome = gross * (1 - min(max(s.deductionPercent, 0), 100) / 100)

        return PeriodSummary(
            start: start,
            lastDay: PayCalendar.addDays(6, to: start),
            workedHours: worked,
            standbyHours: standby,
            holidayHours: holiday,
            regularHours: regular,
            overtimeHours: overtime,
            regularPay: regularPay,
            overtimePay: overtimePay,
            holidayPay: holidayPay,
            grossPay: gross,
            estimatedTakeHome: takeHome,
            settings: s
        )
    }
}
