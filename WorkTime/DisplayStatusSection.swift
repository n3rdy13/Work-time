import SwiftUI

/// Shows whether the widget and Live Activity are working. There's no debugger
/// on a sideloaded app, so this is where problems show up.
struct DisplayStatusSection: View {
    var body: some View {
        Section {
            LabeledContent("Widget data") {
                Text(SharedGroup.isAvailable ? "OK" : "No access")
                    .foregroundStyle(SharedGroup.isAvailable ? .green : .red)
            }
            LabeledContent("Live Activity", value: ShiftActivity.shared.status)
        } header: {
            Text("Widget & Live Activity")
        } footer: {
            Text("In iPhone Settings → General → CarPlay → your car, you can add the Hours This Week widget. Pay is never shown on the widget or Live Activity.")
        }
    }
}
