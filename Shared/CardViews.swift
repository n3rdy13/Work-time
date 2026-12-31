import SwiftUI

// Views for the widget and Live Activity. No pay amounts here: these show on the
// Lock Screen and in CarPlay.

/// Counts up by itself; the system draws it, so no updates are needed.
struct ClockTimer: View {
    let day: OpenDay

    var body: some View {
        Text(timerInterval: day.timerStart...day.timerStart.addingTimeInterval(72 * 3600),
             countsDown: false)
            .monospacedDigit()
            .lineLimit(1)
    }
}

/// Small widget: Home Screen, StandBy and CarPlay.
struct WeekWidgetView: View {
    let status: WeekStatus?

    var body: some View {
        if let status {
            VStack(alignment: .leading, spacing: 0) {
                Label(status.clockedIn ? "Clocked in" : "Clocked out",
                      systemImage: status.clockedIn ? "clock.fill" : "moon.zzz.fill")
                    .font(.headline)
                    .foregroundStyle(status.clockedIn ? Color.green : Color.secondary)
                Spacer(minLength: 2)
                Text(Fmt.trimmed(status.worked))
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                Text("hours this week")
                    .font(.subheadline)
                Spacer(minLength: 2)
                Group {
                    if status.overtime > 0 {
                        Text("\(Fmt.trimmed(status.overtime)) overtime").foregroundStyle(.orange)
                    } else {
                        Text("\(Fmt.trimmed(status.left)) until OT")
                    }
                }
                .font(.headline)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            Text("Open Work Time to load your hours")
                .font(.headline)
                .multilineTextAlignment(.center)
        }
    }
}

/// Live Activity on the Lock Screen.
struct ActivityLockView: View {
    let state: WorkActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("On the clock").font(.subheadline.weight(.semibold)).foregroundStyle(.green)
                    ClockTimer(day: state.day)
                        .font(.system(size: 46, weight: .bold, design: .rounded))
                        .minimumScaleFactor(0.6)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 0) {
                    Text("Started").font(.subheadline).foregroundStyle(.secondary)
                    Text(Fmt.time(state.day.firstIn))
                        .font(.title2.bold())
                        .lineLimit(1)
                }
                .fixedSize()
            }
            if isStale {
                Text(state.hasFollowUp ? "The timer continues on the newer card."
                                       : "Open Work Time to keep the timer going.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
    }
}

/// Live Activity in CarPlay (and Apple Watch).
struct ActivitySmallView: View {
    let state: WorkActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ClockTimer(day: state.day)
                .font(.system(size: 38, weight: .bold, design: .rounded))
                .foregroundStyle(.green)
            Text("Started \(Fmt.time(state.day.firstIn))")
                .font(.headline)
                .lineLimit(1)
        }
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}
