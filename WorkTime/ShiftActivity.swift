import ActivityKit
import Foundation
import WidgetKit

/// Keeps the Live Activity matching the clock. Clocking in and out never depends
/// on this: hours are saved first, and any failure here is only recorded.
@MainActor
final class ShiftActivity {
    static let shared = ShiftActivity()
    typealias Card = Activity<WorkActivityAttributes>

    /// Apple ends a Live Activity after 8 hours. A second card is scheduled to
    /// start shortly before that, so a shift of up to about 16 hours stays covered.
    static let handover: TimeInterval = (7 * 60 + 55) * 60
    /// Opening the app replaces a card older than this, which restarts the 8 hours.
    static let refreshAge: TimeInterval = 2 * 3600

    private static let statusKey = "worktime.liveActivity.status"
    private(set) var status: String {
        get { UserDefaults.standard.string(forKey: Self.statusKey) ?? "Not used yet" }
        set { UserDefaults.standard.set(newValue, forKey: Self.statusKey) }
    }

    private var last: Task<Void, Never>?

    /// Runs one at a time, always from the latest saved data.
    @discardableResult
    func sync(refresh: Bool = false) -> Task<Void, Never> {
        let previous = last
        let task = Task { @MainActor in
            await previous?.value
            await self.apply(refresh: refresh)
        }
        last = task
        return task
    }

    /// Siri calls this so iOS doesn't suspend the app before the card changes.
    func finish() async {
        await last?.value
    }

    private func apply(refresh: Bool) async {
        let cards = Card.activities
        let data = TimeStore.shared.data
        guard let day = HoursRules.openDay(data.shifts, rounding: data.settings.rounding) else {
            for card in cards { await card.end(nil, dismissalPolicy: .immediate) }
            if !cards.isEmpty { status = "Ended \(Fmt.time(Date()))" }
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            status = "Turned off in iPhone Settings"
            return
        }

        let now = Date()
        let running = cards
            .filter { $0.activityState == .active || $0.activityState == .stale }
            .max { $0.attributes.beginsAt < $1.attributes.beginsAt }
        let waiting = cards.contains { $0.activityState == .pending }

        if let running, running.content.state.day == day {
            let age = now.timeIntervalSince(running.attributes.beginsAt)
            if !refresh || (age < Self.refreshAge && waiting) { return }
        }

        do {
            let state = WorkActivityAttributes.ContentState(day: day)
            let handoverDate = now.addingTimeInterval(Self.handover)
            let card = try Card.request(
                attributes: WorkActivityAttributes(beginsAt: now),
                content: ActivityContent(state: state, staleDate: handoverDate, relevanceScore: 50),
                pushType: nil)
            for old in cards { await old.end(nil, dismissalPolicy: .immediate) }
            status = "Started \(Fmt.time(now))"
            await scheduleFollowUp(for: card, day: day, at: handoverDate)
        } catch {
            status = "Couldn't start: \(error.localizedDescription)"
        }
    }

    private func scheduleFollowUp(for card: Card, day: OpenDay, at date: Date) async {
        do {
            _ = try Card.request(
                attributes: WorkActivityAttributes(beginsAt: date),
                content: ActivityContent(state: WorkActivityAttributes.ContentState(day: day),
                                         staleDate: date.addingTimeInterval(Self.handover),
                                         relevanceScore: 100),
                pushType: nil,
                style: .standard,
                alertConfiguration: AlertConfiguration(title: "Still on the clock",
                                                       body: "Your shift timer is still running.",
                                                       sound: .default),
                start: date)
            await card.update(ActivityContent(
                state: WorkActivityAttributes.ContentState(day: day, hasFollowUp: true),
                staleDate: date, relevanceScore: 50))
            status += ", continues at \(Fmt.time(date))"
        } catch {
            // Opening the app later in the shift tries again.
            status += ", 8-hour limit applies (\(error.localizedDescription))"
        }
    }
}
