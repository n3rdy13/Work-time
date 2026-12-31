import SwiftUI

@main
struct WorkTimeApp: App {
    @StateObject private var store = TimeStore.shared
    @StateObject private var router = AppRouter.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(router)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            ClockView()
                .tabItem { Label("Clock", systemImage: "clock") }
            PeriodsView()
                .tabItem { Label("Pay Periods", systemImage: "calendar") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { TimeStore.shared.updateDisplays(refresh: true) }
        }
        .sheet(item: $router.timesheet) { request in
            TimesheetView(periodStart: request.periodStart)
                .environmentObject(TimeStore.shared)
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
