import ActivityKit
import SwiftUI
import WidgetKit

@main
struct WorkTimeWidgets: WidgetBundle {
    var body: some Widget {
        WeekWidget()
        WorkLiveActivity()
    }
}

// MARK: - Small widget

struct WeekEntry: TimelineEntry {
    let date: Date
    let status: WeekStatus?
}

struct WeekProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeekEntry {
        WeekEntry(date: Date(), status: WeekStatus(clockedIn: true, worked: 31.25, overtime: 0, left: 8.75))
    }

    func getSnapshot(in context: Context, completion: @escaping (WeekEntry) -> Void) {
        let now = Date()
        if let snapshot = SharedGroup.snapshot {
            completion(WeekEntry(date: now, status: snapshot.status(at: now)))
        } else {
            completion(context.isPreview ? placeholder(in: context) : WeekEntry(date: now, status: nil))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WeekEntry>) -> Void) {
        let now = Date()
        guard let snapshot = SharedGroup.snapshot else {
            completion(Timeline(entries: [WeekEntry(date: now, status: nil)], policy: .never))
            return
        }
        var dates = [now]
        if snapshot.status(at: now).clockedIn {
            // Step forward every quarter hour. The app reloads this on every change.
            let quarter: Double = 15 * 60
            let next = (now.timeIntervalSinceReferenceDate / quarter).rounded(.down) * quarter + quarter
            dates += (0..<64).map { Date(timeIntervalSinceReferenceDate: next + Double($0) * quarter) }
        } else {
            // Nothing changes until the new week starts on Sunday.
            dates.append(PayCalendar.addDays(7, to: PayCalendar.periodStart(containing: now)))
        }
        completion(Timeline(entries: dates.map { WeekEntry(date: $0, status: snapshot.status(at: $0)) },
                            policy: .atEnd))
    }
}

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "worktime.week", provider: WeekProvider()) { entry in
            WeekWidgetView(status: entry.status)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Hours This Week")
        .description("Clocked in or out, hours this week, and hours left before overtime.")
        .supportedFamilies([.systemSmall])
    }
}

// MARK: - Live Activity

struct WorkLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkActivityAttributes.self) { context in
            ActivityContentView(state: context.state, isStale: context.isStale)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text("On the clock").font(.headline).foregroundStyle(.green)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("Started \(Fmt.time(context.state.day.firstIn))").font(.headline)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ClockTimer(day: context.state.day)
                        .font(.system(size: 46, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            } compactLeading: {
                Image(systemName: "clock.fill").foregroundStyle(.green)
            } compactTrailing: {
                ClockTimer(day: context.state.day)
                    .multilineTextAlignment(.trailing)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: 60)
            } minimal: {
                Image(systemName: "clock.fill").foregroundStyle(.green)
            }
        }
        // .small is what CarPlay shows.
        .supplementalActivityFamilies([.small])
    }
}

struct ActivityContentView: View {
    @Environment(\.activityFamily) private var family
    let state: WorkActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        switch family {
        case .small: ActivitySmallView(state: state)
        default: ActivityLockView(state: state, isStale: isStale)
        }
    }
}
