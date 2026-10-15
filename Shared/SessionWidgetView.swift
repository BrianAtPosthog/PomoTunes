import PomoCore
import SwiftUI
import WidgetKit

/// The widget's content. Lives in Shared so the app can render it too (for previews/snapshots).
struct SessionWidgetView: View {
    let state: TimerState
    /// The timeline entry date; used as the lower bound for self-counting timer text.
    var now: Date = Date()
    /// Lets the app render the medium layout outside WidgetKit (previews/snapshots).
    var familyOverride: WidgetFamily?
    @Environment(\.widgetFamily) private var environmentFamily
    private var family: WidgetFamily { familyOverride ?? environmentFamily }

    private var accent: Color { Theme.accent(for: state.phase) }

    var body: some View {
        Group {
            switch state.phase {
            case .idle: idleView
            case .finished: finishedView
            case .focus, .shortBreak: activeView
            }
        }
        .containerBackground(for: .widget) { Color(nsColor: .windowBackgroundColor) }
    }

    private var activeView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: state.phase.symbolName)
                Text(state.phase.title)
                Spacer()
                if !state.isRunning {
                    Text("Paused")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(.quaternary, in: Capsule())
                }
            }
            .font(.callout.weight(.semibold))
            .foregroundStyle(accent)

            Spacer(minLength: 0)

            countdown
                .font(Theme.countdownFont(size: family == .systemSmall ? 40 : 46))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)

            progress

            HStack {
                Text("Pomodoro \(state.currentPomodoro) of \(state.totalPomodoros)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                dots
            }
        }
    }

    @ViewBuilder private var countdown: some View {
        if state.isRunning, let end = state.phaseEnd, end > now {
            Text(timerInterval: now...end, countsDown: true)
        } else {
            Text(formatClock(state.remaining(at: now)))
        }
    }

    @ViewBuilder private var progress: some View {
        if state.isRunning, let start = state.phaseStart, let end = state.phaseEnd, end > now {
            ProgressView(timerInterval: start...end, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                .tint(accent)
        } else {
            let done = state.phaseDuration > 0 ? 1 - Double(state.remaining(at: now)) / Double(state.phaseDuration) : 0
            ProgressView(value: min(max(done, 0), 1)).tint(accent)
        }
    }

    @ViewBuilder private var dots: some View {
        if state.totalPomodoros <= 8 {
            HStack(spacing: 4) {
                ForEach(1...max(state.totalPomodoros, 1), id: \.self) { i in
                    Circle()
                        .fill(i < state.currentPomodoro || (i == state.currentPomodoro && state.phase == .shortBreak) ? accent : (i == state.currentPomodoro ? accent.opacity(0.5) : Color.secondary.opacity(0.3)))
                        .frame(width: 6, height: 6)
                }
            }
        }
    }

    private var idleView: some View {
        VStack(spacing: 8) {
            Image(systemName: "timer").font(.largeTitle).foregroundStyle(Theme.accent(for: .focus))
            Text("No session").font(.headline)
            Text("Start one from the menu bar").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var finishedView: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill").font(.largeTitle).foregroundStyle(Theme.accent(for: .finished))
            Text("Session complete").font(.headline)
            Text("\(state.totalPomodoros) pomodoro\(state.totalPomodoros == 1 ? "" : "s") done").font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
