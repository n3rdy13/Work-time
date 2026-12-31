import SwiftUI
import WidgetKit

@main
struct WorkTimeWidgets: WidgetBundle {
    var body: some Widget {
        TestWidget()
    }
}

struct TestEntry: TimelineEntry {
    let date: Date
    let hasGroup: Bool
    let number: Int?

    static var current: TestEntry {
        TestEntry(date: Date(), hasGroup: SharedGroup.isAvailable, number: SharedGroup.testNumber)
    }
}

struct TestProvider: TimelineProvider {
    func placeholder(in context: Context) -> TestEntry {
        TestEntry(date: Date(), hasGroup: true, number: 123)
    }

    func getSnapshot(in context: Context, completion: @escaping (TestEntry) -> Void) {
        completion(.current)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TestEntry>) -> Void) {
        // The app asks for a reload whenever the number changes.
        completion(Timeline(entries: [.current], policy: .never))
    }
}

struct TestWidgetView: View {
    let entry: TestEntry

    var body: some View {
        VStack(spacing: 4) {
            Text("Work Time test").font(.caption)
            if !entry.hasGroup {
                Text("No group access").font(.title2.bold())
            } else if let number = entry.number {
                Text(String(number)).font(.system(size: 52, weight: .bold, design: .rounded))
            } else {
                Text("No number yet").font(.title2.bold())
            }
        }
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.6)
        .containerBackground(.background, for: .widget)
    }
}

struct TestWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "worktime.test", provider: TestProvider()) { entry in
            TestWidgetView(entry: entry)
        }
        .configurationDisplayName("Work Time Test")
        .description("Shows the test number sent from the app.")
        .supportedFamilies([.systemSmall])
    }
}
