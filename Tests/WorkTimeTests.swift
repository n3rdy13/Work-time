import ActivityKit
import SwiftUI
import XCTest
@testable import WorkTime

@MainActor
final class WorkTimeTests: XCTestCase {
    private var store: TimeStore { .shared }

    override func setUp() async throws {
        for shift in store.data.shifts { store.delete(shift) }
        store.updateSettings(PaySettings())
        await ShiftActivity.shared.finish()
    }

    private func date(_ s: String) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: s)!
    }

    // MARK: Math

    /// The formula exactly as it was before the widget existed.
    private func oldWorked(_ shifts: [Shift], _ start: Date, _ days: Int, _ mode: RoundingMode, _ now: Date) -> Double {
        let end = PayCalendar.addDays(days, to: start)
        return shifts.filter { $0.start >= start && $0.start < end }
            .reduce(0) { $0 + $1.rounded(mode).hours(asOf: now) }
    }

    func testTotalsMatchOldFormula() {
        let sunday = PayCalendar.periodStart(containing: date("2026-12-23 12:00"))
        for i in 0..<300 {
            let mode = RoundingMode.allCases[i % 3]
            let now = sunday.addingTimeInterval(.random(in: 0...(9 * 86400)))
            var shifts = (0..<Int.random(in: 0...12)).map { _ -> Shift in
                let s = sunday.addingTimeInterval(.random(in: -86400...(8 * 86400)))
                return Shift(start: s, end: s.addingTimeInterval(.random(in: 0...50000)))
            }
            if i % 2 == 0 { shifts.append(Shift(start: now.addingTimeInterval(-.random(in: 0...40000)), end: nil)) }
            XCTAssertEqual(HoursRules.worked(shifts, startingIn: HoursRules.weekRange(startingOn: sunday), rounding: mode, now: now),
                           oldWorked(shifts, sunday, 7, mode, now))
            XCTAssertEqual(HoursRules.worked(shifts, startingIn: HoursRules.dayRange(now), rounding: mode, now: now),
                           oldWorked(shifts, PayCalendar.startOfDay(now), 1, mode, now))
        }
    }

    func testWidgetStatusRoundingWeekAndOvertime() {
        var data = AppData()
        // Saturday belongs to the week before.
        data.shifts = [Shift(start: date("2026-12-19 08:00"), end: date("2026-12-19 17:00"))]
        for d in 21...24 { // Mon–Thu, 7:58–5:04 is 8:00–5:00 on the timesheet
            data.shifts.append(Shift(start: date("2026-12-\(d) 07:58"), end: date("2026-12-\(d) 17:04")))
        }
        data.days["2026-12-22"] = { var i = DayInfo(); i.standbyHours = 9; return i }()
        data.shifts.append(Shift(start: date("2026-12-25 08:03"), end: nil))
        let now = date("2026-12-25 11:20")
        let snap = WidgetSnapshot(data: data, now: now)
        XCTAssertEqual(snap.shifts.count, 5)
        XCTAssertEqual(snap.status(at: now), WeekStatus(clockedIn: true, worked: 39.25, overtime: 0, left: 0.75))
        XCTAssertEqual(snap.status(at: date("2026-12-25 13:00")), WeekStatus(clockedIn: true, worked: 41, overtime: 1, left: 0))
        // A new week starts at zero on Sunday.
        XCTAssertEqual(snap.status(at: date("2026-12-27 00:00")).worked, 0)
    }

    func testTimerSkipsBreaks() {
        let shifts = [Shift(start: date("2026-12-23 07:58"), end: date("2026-12-23 12:00")),
                      Shift(start: date("2026-12-23 13:01"), end: nil)]
        let day = HoursRules.openDay(shifts, rounding: .nearestQuarter)
        XCTAssertEqual(day?.firstIn, date("2026-12-23 08:00"))
        // 4 hours before lunch, so at 1:00 PM the timer reads 4:00:00.
        XCTAssertEqual(day?.timerStart, date("2026-12-23 09:00"))
        XCTAssertNil(HoursRules.openDay([shifts[0]], rounding: .nearestQuarter))
    }

    func testSnapshotHasNoPay() throws {
        var data = AppData()
        data.settings.hourlyRate = 98.76
        let json = String(decoding: try JSONEncoder().encode(WidgetSnapshot(data: data, now: Date())), as: UTF8.self)
        XCTAssertFalse(json.contains("98.76"))
        XCTAssertFalse(json.lowercased().contains("rate"))
    }

    // MARK: Saved data

    func testExistingFileStillLoads() throws {
        let json = """
        {"days":{"2026-12-22":{"holidayHours":8,"note":"Job","standbyHours":2}},
         "settings":{"deductionPercent":0,"hourlyRate":30,"overtimeAfterHours":40,"overtimeMultiplier":1.5,"rounding":"nearestQuarter"},
         "shifts":[{"end":"2026-12-22T23:00:00Z","id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","start":"2026-12-22T14:00:00Z"}]}
        """
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("old.json")
        try Data(json.utf8).write(to: url)
        try store.importBackup(from: url)
        XCTAssertEqual(store.data.shifts.count, 1)
        XCTAssertEqual(store.data.settings.hourlyRate, 30)
        XCTAssertEqual(store.data.days["2026-12-22"]?.holidayHours, 8)
        let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("worktime.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }

    // MARK: Live Activity

    private func cards(_ state: ActivityState) -> Int {
        ShiftActivity.Card.activities.filter { $0.activityState == state }.count
    }

    func testSiriClockInAndOut() async throws {
        XCTAssertTrue(ActivityAuthorizationInfo().areActivitiesEnabled)
        _ = try await ClockInIntent().perform()
        print("STATUS after clock in:", ShiftActivity.shared.status)
        XCTAssertTrue(store.isClockedIn)
        XCTAssertEqual(cards(.active), 1)
        XCTAssertEqual(cards(.pending), 1, "follow-up card")
        if SharedGroup.isAvailable { XCTAssertEqual(SharedGroup.snapshot?.status(at: Date()).clockedIn, true) }
        print("GROUP available in simulator:", SharedGroup.isAvailable)

        // Reopening the app soon after changes nothing.
        let id = ShiftActivity.Card.activities.first { $0.activityState == .active }?.id
        store.updateDisplays(refresh: true)
        await ShiftActivity.shared.finish()
        XCTAssertEqual(ShiftActivity.Card.activities.first { $0.activityState == .active }?.id, id)

        _ = try await ClockOutIntent().perform()
        try await Task.sleep(for: .seconds(2))
        XCTAssertFalse(store.isClockedIn)
        XCTAssertEqual(cards(.active) + cards(.pending) + cards(.stale), 0)
    }

    func testEditingClockInUpdatesCard() async throws {
        store.clockIn()
        await ShiftActivity.shared.finish()
        var shift = try XCTUnwrap(store.openShift)
        shift.start = shift.start.addingTimeInterval(-3600)
        store.upsert(shift)
        await ShiftActivity.shared.finish()
        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(cards(.active), 1)
        XCTAssertEqual(cards(.pending), 1)
        XCTAssertEqual(ShiftActivity.Card.activities.first { $0.activityState == .active }?.content.state.day,
                       HoursRules.openDay(store.data.shifts, rounding: .nearestQuarter))
        store.clockOut()
        await ShiftActivity.shared.finish()
    }

    // MARK: Pictures

    private func shot(_ name: String, _ size: CGSize, dark: Bool = true, @ViewBuilder _ view: () -> some View) {
        let content = view()
            .frame(width: size.width, height: size.height)
            .background(dark ? Color.black : Color.white)
            .environment(\.colorScheme, dark ? .dark : .light)
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            return XCTFail("No window scene")
        }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.windowLevel = .alert
        let host = UIHostingController(rootView: content)
        host.safeAreaRegions = []
        window.rootViewController = host
        window.isHidden = false
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        try? image.pngData()?.write(to: URL(fileURLWithPath: "/tmp/worktime-shots/\(name).png"))
    }

    func testRenderScreens() {
        let small = CGSize(width: 158, height: 158)
        func widget(_ s: WeekStatus) -> some View { WeekWidgetView(status: s).padding(16) }
        shot("widget-in", small) { widget(WeekStatus(clockedIn: true, worked: 31.25, overtime: 0, left: 8.75)) }
        shot("widget-out", small, dark: false) { widget(WeekStatus(clockedIn: false, worked: 27, overtime: 0, left: 13)) }
        shot("widget-ot", small) { widget(WeekStatus(clockedIn: true, worked: 52.75, overtime: 12.75, left: 0)) }
        let now = Date()
        let day = OpenDay(firstIn: PayCalendar.calendar.date(bySettingHour: 10, minute: 45, second: 0, of: now)!,
                          timerStart: now.addingTimeInterval(-(10 * 3600 + 23 * 60 + 45)))
        let state = WorkActivityAttributes.ContentState(day: day, hasFollowUp: true)
        shot("activity-lock", CGSize(width: 371, height: 110)) { ActivityLockView(state: state, isStale: false) }
        shot("activity-lock-stale", CGSize(width: 371, height: 130)) { ActivityLockView(state: state, isStale: true) }
        shot("activity-carplay", CGSize(width: 200, height: 84)) { ActivitySmallView(state: state) }
    }
}
