import PomoCore
import SwiftUI

struct WatchSessionView: View {
    @Environment(WatchModel.self) private var model
    private var state: TimerState { model.state }
    private var accent: Color { Theme.accent(for: state.phase) }
    private var breathing: BreathingWindow? {
        BreathingWindow.current(state: state, style: model.snapshot.breathing, seconds: model.snapshot.breathingSeconds, now: model.now)
    }

    var body: some View {
        Group {
            switch state.phase {
            case .idle: idle
            case .finished: finished
            case .focus, .shortBreak, .longBreak: active
            }
        }
        .navigationTitle("PomoTunes")
    }

    private var active: some View {
        VStack(spacing: 8) {
            if let breathing {
                BreathingView(window: breathing, accent: accent, compact: true)
                    .frame(width: 130, height: 130)
            } else {
            ProgressRing(progress: model.progress, accent: accent, lineWidth: 8) {
                VStack(spacing: 0) {
                    countdown
                        .font(Theme.countdownFont(size: 34))
                        .monospacedDigit()
                    Text(state.phase.title)
                        .font(.caption2)
                        .foregroundStyle(accent)
                }
            }
            .frame(width: 120, height: 120)
            }

            HStack(spacing: 6) {
                PomodoroDots(current: state.currentPomodoro, total: state.totalPomodoros, phase: state.phase, accent: accent, size: 6)
                Text("\(state.currentPomodoro)/\(state.totalPomodoros)").font(.caption2).foregroundStyle(.secondary)
            }
            if let title = state.taskTitle, !title.isEmpty {
                Text(title).font(.caption2).lineLimit(1).foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                Button { model.send(state.isRunning ? .pause : .resume) } label: {
                    Image(systemName: state.isRunning ? "pause.fill" : "play.fill")
                }
                .tint(accent)
                Button { model.send(.skip) } label: { Image(systemName: "forward.end.fill") }
                Button(role: .destructive) { model.send(.reset) } label: { Image(systemName: "stop.fill") }
            }
            .controlSize(.small)
        }
    }

    @ViewBuilder private var countdown: some View {
        if state.isRunning, let end = state.phaseEnd, end > model.now {
            Text(timerInterval: model.now...end, countsDown: true)
        } else {
            Text(formatClock(model.remaining))
        }
    }

    private var idle: some View {
        VStack(spacing: 8) {
            Image(systemName: "timer").font(.title).foregroundStyle(Theme.accent(for: .focus))
            Text("No session").font(.headline)
            Text(model.phoneReachable ? "Start one on your iPhone" : "Open PomoTunes on your iPhone")
                .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }

    private var finished: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill").font(.title).foregroundStyle(Theme.accent(for: .finished))
            Text("Session complete").font(.headline)
            Button("Done") { model.send(.reset) }.controlSize(.small)
        }
    }
}
