import SwiftUI
import WidgetKit

/// Temporary: checks that the widget extension survived signing and can read shared data.
struct WidgetTestSection: View {
    @State private var number = SharedGroup.testNumber

    private var widgetID: String {
        guard let url = Bundle.main.builtInPlugInsURL?.appendingPathComponent("WorkTimeWidget.appex"),
              let id = Bundle(url: url)?.bundleIdentifier else { return "Missing" }
        return id
    }

    var body: some View {
        Section {
            LabeledContent("App Group") {
                Text(SharedGroup.isAvailable ? "OK" : "No access")
                    .foregroundStyle(SharedGroup.isAvailable ? .green : .red)
            }
            LabeledContent("Number", value: number.map { String($0) } ?? "None")
            Button("Send New Number to Widget") {
                SharedGroup.testNumber = Int.random(in: 100...999)
                number = SharedGroup.testNumber
                WidgetCenter.shared.reloadAllTimelines()
            }
            LabeledContent("App ID", value: Bundle.main.bundleIdentifier ?? "Unknown")
                .font(.footnote)
            LabeledContent("Widget ID", value: widgetID)
                .font(.footnote)
        } header: {
            Text("Widget Test")
        } footer: {
            Text("The Work Time Test widget should show the same number. This doesn't touch your saved hours.")
        }
    }
}
