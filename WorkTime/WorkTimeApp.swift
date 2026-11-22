import SwiftUI

@main
struct WorkTimeApp: App {
    @StateObject private var store = TimeStore.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
    }
}

struct ContentView: View {
    var body: some View {
        TabView {
            ClockView()
                .tabItem { Label("Clock", systemImage: "clock") }
            PeriodsView()
                .tabItem { Label("Pay Periods", systemImage: "calendar") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
    }
}

/// A list row whose value refreshes every minute (so open shifts keep counting).
struct LiveValueRow: View {
    let title: String
    var color: Color = .primary
    let value: (Date) -> String

    var body: some View {
        TimelineView(.everyMinute) { context in
            LabeledContent(title) {
                Text(value(context.date))
                    .foregroundStyle(color)
                    .monospacedDigit()
            }
        }
    }
}
