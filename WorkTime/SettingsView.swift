import SwiftUI
import AppIntents
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var store: TimeStore
    @State private var settings = PaySettings()
    @State private var loaded = false
    @State private var showImporter = false
    @State private var importTarget = ImportTarget.backup

    private enum ImportTarget { case backup, template }
    @State private var importMessage: String?
    @State private var templateLoaded = TimesheetRenderer.hasTemplate
    @FocusState private var focusedField: Field?

    private enum Field: Hashable { case rate, threshold, multiplier, deduction }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Hourly Rate") {
                        TextField("25.00", value: $settings.hourlyRate, format: .currency(code: "USD"))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .focused($focusedField, equals: .rate)
                    }
                    LabeledContent("Overtime After (hrs/week)") {
                        TextField("40", value: $settings.overtimeAfterHours, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .focused($focusedField, equals: .threshold)
                    }
                    LabeledContent("Overtime Multiplier") {
                        TextField("1.5", value: $settings.overtimeMultiplier, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .focused($focusedField, equals: .multiplier)
                    }
                    LabeledContent("Est. Deductions %") {
                        TextField("0", value: $settings.deductionPercent, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .focused($focusedField, equals: .deduction)
                    }
                } header: {
                    Text("Pay")
                } footer: {
                    Text("Pay periods run Sunday through Saturday. Overtime is worked hours over the limit in each period. Standby is tracked separately and isn't counted in pay. Set Deductions above 0 to also see a rough take-home estimate.")
                }

                Section {
                    Text("“Hey Siri, clock me in with Work Time”")
                    Text("“Hey Siri, clock me out with Work Time”")
                    Text("“Hey Siri, log standby with Work Time”")
                    Text("“Hey Siri, what's my paycheck in Work Time”")
                    Text("“Hey Siri, copy my hours for last week in Work Time”")
                    Text("“Hey Siri, make my timesheet in Work Time”")
                    ShortcutsLink()
                } header: {
                    Text("Siri")
                } footer: {
                    Text("To say just “Hey Siri, clock me in,” make a shortcut in the Shortcuts app named “Clock me in” that runs Work Time's Clock In action. Do the same for the others.")
                }

                Section {
                    Picker("Round Times", selection: $settings.rounding) {
                        ForEach(RoundingMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    LabeledContent("Form Image") {
                        Text(templateLoaded ? "Loaded" : "Not loaded")
                            .foregroundStyle(templateLoaded ? .green : .orange)
                    }
                    TemplateImportButtons(
                        onPickFile: {
                            importTarget = .template
                            showImporter = true
                        },
                        onResult: { text in
                            templateLoaded = TimesheetRenderer.hasTemplate
                            importMessage = text
                        }
                    )
                } header: {
                    Text("Timesheet")
                } footer: {
                    Text("Rounding applies to the timesheet, the hours list, daily totals and pay. Your actual clock times are kept, so you can change this anytime. The form image is the blank form with your header and signature. It stays on this phone only.")
                }

                DisplayStatusSection()

                Section("Data") {
                    ShareLink(item: store.exportFileURL()) {
                        Label("Export Backup", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        importTarget = .backup
                        showImporter = true
                    } label: {
                        Label("Restore From Backup", systemImage: "square.and.arrow.down")
                    }
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focusedField = nil }
                }
            }
            .onAppear {
                guard !loaded else { return }
                settings = store.data.settings
                loaded = true
            }
            .onChange(of: settings) { _, newValue in
                if loaded { store.updateSettings(newValue) }
            }
            .fileImporter(isPresented: $showImporter,
                          allowedContentTypes: importTarget == .template ? [.image] : [.json]) { result in
                switch result {
                case .success(let url) where importTarget == .template:
                    do {
                        try TimesheetRenderer.importTemplate(from: url)
                        templateLoaded = TimesheetRenderer.hasTemplate
                        importMessage = "Timesheet form loaded."
                    } catch {
                        importMessage = error.localizedDescription
                    }
                case .success(let url):
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    do {
                        try store.importBackup(from: url)
                        settings = store.data.settings
                        importMessage = "Backup restored."
                    } catch {
                        importMessage = "That file couldn't be read as a Work Time backup."
                    }
                case .failure:
                    importMessage = "Couldn't open that file."
                }
            }
            .alert(importMessage ?? "", isPresented: Binding(
                get: { importMessage != nil },
                set: { if !$0 { importMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            }
        }
    }
}
