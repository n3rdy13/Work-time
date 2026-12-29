import SwiftUI
import UIKit
import CoreText
import UniformTypeIdentifiers
import PhotosUI

// MARK: - Data for one paper timesheet

struct TimesheetRow {
    var timeIn = ""
    var timeOut = ""
    var lunch = ""
    var total = ""
    var standby = ""
}

struct TimesheetData {
    var rows: [TimesheetRow]          // Sunday ... Saturday
    var weekEnding: Date              // the Saturday
    var totalHours: Double
}

extension TimeStore {
    /// Builds the paper timesheet for the Sun–Sat week starting at `start`.
    /// - Time In = first clock-in of the day, Time Out = last clock-out.
    /// - Less Lunch = time between clock-out and clock-in back again that day.
    /// - Total = worked hours + holiday hours. Standby is shown but not totaled.
    func timesheetData(periodStart start: Date) -> TimesheetData {
        let days = PayCalendar.days(inPeriodStarting: start)
        var rows: [TimesheetRow] = []
        var weekTotal = 0.0

        for day in days {
            var row = TimesheetRow()
            let closed = shifts(on: day).filter { $0.end != nil }.map { reported($0) }
            let info = dayInfo(for: day)

            if let first = closed.first, let lastEnd = closed.compactMap({ $0.end }).max() {
                let worked = closed.reduce(0) { $0 + $1.hours() }
                let span = lastEnd.timeIntervalSince(first.start) / 3600
                let lunch = max(0, span - worked)
                let total = worked + info.holidayHours
                row.timeIn = Fmt.plainTime(first.start)
                row.timeOut = Fmt.plainTime(lastEnd)
                row.lunch = Self.lunchText(lunch)
                row.total = Fmt.trimmed(total)
                weekTotal += total
            } else if info.holidayHours > 0 {
                row.timeIn = "HOLIDAY"
                row.total = Fmt.trimmed(info.holidayHours)
                weekTotal += info.holidayHours
            }

            if info.standbyHours > 0 {
                row.standby = Fmt.hours(info.standbyHours)
            }
            rows.append(row)
        }

        return TimesheetData(rows: rows, weekEnding: days[6], totalHours: weekTotal)
    }

    /// "0:00", "0:30", "1:00"
    static func lunchText(_ hours: Double) -> String {
        let minutes = Int((hours * 60).rounded())
        return String(format: "%d:%02d", minutes / 60, minutes % 60)
    }
}

// MARK: - Drawing onto the form photo

enum TimesheetRenderer {
    // Positions were measured on a 1500-px-wide layout and scaled to the template.
    private static let layoutWidth: CGFloat = 1500
    private static let rowBaselines: [CGFloat] = [688, 724, 760, 796, 832, 868, 904] // SUN...SAT
    private static let colIn: CGFloat = 452
    private static let colOut: CGFloat = 628
    private static let colLunch: CGFloat = 800
    private static let colTotal: CGFloat = 982
    private static let colStandby: CGFloat = 1172
    // The old sheets used (15, 35, 110) in the photo's Display P3 space; this is the same color in sRGB.
    private static let ink = UIColor(red: 7 / 255, green: 36 / 255, blue: 115 / 255, alpha: 1)

    // The form photo has a signature and personal details on it, so it isn't in the
    // (public) repo. It's loaded once from Files and kept in the app's own storage.
    static var templateURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TimesheetTemplate")
    }

    static var hasTemplate: Bool {
        FileManager.default.fileExists(atPath: templateURL.path)
    }

    static func templateImage() -> UIImage? {
        UIImage(contentsOfFile: templateURL.path)
    }

    struct TemplateError: LocalizedError {
        var errorDescription: String?
    }

    static func importTemplate(from url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        try importTemplate(data: try Data(contentsOf: url))
    }

    static func importTemplate(data: Data) throws {
        guard let image = UIImage(data: data), image.size.width >= 1000 else {
            throw TemplateError(errorDescription: "That doesn't look like the timesheet form image.")
        }
        let dir = templateURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try data.write(to: templateURL, options: .atomic)
    }

    private static func font(pixelSize: CGFloat) -> CTFont {
        if let url = Bundle.main.url(forResource: "LiberationSans-Regular", withExtension: "ttf"),
           let provider = CGDataProvider(url: url as CFURL),
           let cgFont = CGFont(provider) {
            return CTFontCreateWithGraphicsFont(cgFont, pixelSize, nil, nil)
        }
        return CTFontCreateWithName("ArialMT" as CFString, pixelSize, nil)
    }

    static func render(_ data: TimesheetData) -> UIImage? {
        guard let template = templateImage() else { return nil }
        let size = CGSize(width: (template.size.width * template.scale).rounded(),
                          height: (template.size.height * template.scale).rounded())
        let s = size.width / layoutWidth

        // Same pixel sizes the timesheets have always used.
        let small = font(pixelSize: floor(17 * s))
        let big = font(pixelSize: floor(24 * s))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard

        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let c = ctx.cgContext
            template.draw(in: CGRect(origin: .zero, size: size))

            func text(_ string: String, _ x: CGFloat, _ baseline: CGFloat, _ f: CTFont) {
                guard !string.isEmpty else { return }
                let attrs: [NSAttributedString.Key: Any] = [
                    NSAttributedString.Key(kCTFontAttributeName as String): f,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): ink.cgColor
                ]
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attrs))
                c.saveGState()
                c.textMatrix = .identity
                c.translateBy(x: x * s, y: baseline * s)
                c.scaleBy(x: 1, y: -1)
                c.textPosition = .zero
                CTLineDraw(line, c)
                c.restoreGState()
            }

            for (i, row) in data.rows.enumerated() where i < rowBaselines.count {
                let y = rowBaselines[i]
                text(row.timeIn, colIn, y, small)
                text(row.timeOut, colOut, y, small)
                text(row.lunch, colLunch, y, small)
                text(row.total, colTotal, y, small)
                text(row.standby, colStandby, y, small)
            }

            let cal = PayCalendar.calendar
            let comps = cal.dateComponents([.month, .day, .year], from: data.weekEnding)
            text(String(format: "%02d", comps.month ?? 0), 636, 956, small)
            text(String(format: "%02d", comps.day ?? 0), 694, 956, small)
            text(String(comps.year ?? 0), 744, 956, small)
            text(Fmt.trimmed(data.totalHours), 990, 956, big)
        }
    }

    /// Writes the timesheet as a PNG named for its week-ending date.
    static func writePNG(_ image: UIImage, weekEnding: Date) -> URL? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MM-dd-yyyy"
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Timesheet week ending \(f.string(from: weekEnding)).png")
        guard let png = image.pngData() else { return nil }
        do {
            try png.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    /// Saturday (or later in the day) → this week; Sunday–Friday → last week.
    static func defaultPeriodStart(now: Date = Date()) -> Date {
        let current = PayCalendar.periodStart(containing: now)
        let weekday = PayCalendar.calendar.component(.weekday, from: now)
        return weekday == 7 ? current : PayCalendar.addDays(-7, to: current)
    }
}

// MARK: - Loading the form image

/// Photos picker + a Files button. The Files button only asks the parent to show
/// its file importer: a screen can only have one working .fileImporter, so the
/// parent owns it. Results come back as a message for the parent's alert.
struct TemplateImportButtons: View {
    var onPickFile: () -> Void
    var onResult: (String) -> Void
    @State private var photoItem: PhotosPickerItem?

    var body: some View {
        PhotosPicker(selection: $photoItem, matching: .images) {
            Label("Choose Form from Photos", systemImage: "photo.on.rectangle")
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { @MainActor in
                do {
                    guard let data = try await item.loadTransferable(type: Data.self) else {
                        throw TimesheetRenderer.TemplateError(errorDescription: "Couldn't read that photo.")
                    }
                    try TimesheetRenderer.importTemplate(data: data)
                    onResult("Timesheet form loaded.")
                } catch {
                    onResult(error.localizedDescription)
                }
                photoItem = nil
            }
        }
        Button(action: onPickFile) {
            Label("Choose Form from Files", systemImage: "folder")
        }
    }
}

// MARK: - Opening the timesheet from Siri

struct TimesheetRequest: Identifiable {
    let id = UUID()
    let periodStart: Date
}

@MainActor
final class AppRouter: ObservableObject {
    static let shared = AppRouter()
    @Published var timesheet: TimesheetRequest?
}

// MARK: - Screen

struct TimesheetView: View {
    @EnvironmentObject private var store: TimeStore
    @Environment(\.dismiss) private var dismiss

    @State private var periodStart: Date
    @State private var image: UIImage?
    @State private var fileURL: URL?
    @State private var failed = false
    @State private var showFileImporter = false
    @State private var message: String?

    init(periodStart: Date) {
        _periodStart = State(initialValue: periodStart)
    }

    private var weekEnding: Date { PayCalendar.addDays(6, to: periodStart) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack {
                    Button {
                        periodStart = PayCalendar.addDays(-7, to: periodStart)
                    } label: {
                        Image(systemName: "chevron.left").font(.title3.bold())
                    }
                    Spacer()
                    VStack(spacing: 2) {
                        Text("Week ending \(weekEnding.formatted(date: .numeric, time: .omitted))")
                            .font(.headline)
                        Text(Fmt.range(periodStart, weekEnding))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        periodStart = PayCalendar.addDays(7, to: periodStart)
                    } label: {
                        Image(systemName: "chevron.right").font(.title3.bold())
                    }
                }
                .padding(.horizontal)

                if let image {
                    ScrollView {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .padding(.horizontal, 8)
                    }
                } else if failed {
                    ContentUnavailableView {
                        Label("Load the timesheet form", systemImage: "doc.badge.plus")
                    } description: {
                        Text("Choose the blank form image (Timesheet-Form.png) from Photos or Files. You only need to do this once.")
                    } actions: {
                        TemplateImportButtons(
                            onPickFile: { showFileImporter = true },
                            onResult: { text in
                                render()
                                if failed { message = text }
                            }
                        )
                    }
                } else {
                    ProgressView().frame(maxHeight: .infinity)
                }

                if let fileURL {
                    ShareLink(item: fileURL) {
                        Label("Share, Print, or Save", systemImage: "square.and.arrow.up")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .padding(.horizontal)
                }
            }
            .padding(.vertical, 8)
            .navigationTitle("Timesheet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task(id: periodStart) { render() }
            .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.image]) { result in
                switch result {
                case .success(let url):
                    do {
                        try TimesheetRenderer.importTemplate(from: url)
                        render()
                    } catch {
                        message = error.localizedDescription
                    }
                case .failure(let error):
                    message = error.localizedDescription
                }
            }
            .alert(message ?? "", isPresented: Binding(
                get: { message != nil },
                set: { if !$0 { message = nil } }
            )) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private func render() {
        let data = store.timesheetData(periodStart: periodStart)
        guard let img = TimesheetRenderer.render(data) else {
            failed = true
            image = nil
            fileURL = nil
            return
        }
        failed = false
        image = img
        fileURL = TimesheetRenderer.writePNG(img, weekEnding: data.weekEnding)
    }
}
