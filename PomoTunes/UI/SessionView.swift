import PomoCore
import SwiftUI

/// The running (or finished) session: big countdown, phase, progress, and controls.
struct SessionView: View {
    @Environment(AppModel.self) private var model
    private var engine: PomodoroEngine { model.engine }
    /// For previews/snapshots: show this state instead of the engine's.
    var previewState: TimerState?

    private var state: TimerState { previewState ?? engine.state }
    private var remaining: Int { previewState?.remaining() ?? engine.remainingSeconds }
    private var accent: Color { state.phase == .shortBreak ? .teal : .orange }

    var body: some View {
        VStack(spacing: 14) {
            if state.phase == .finished { finished } else { active }
            FooterBar()
        }
        .padding(14)
    }

    private var active: some View {
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: state.phase.symbolName)
                Text(state.phase.title)
                if !state.isRunning {
                    Text("Paused")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(.quaternary, in: Capsule())
                }
                Spacer()
                Text("\(state.currentPomodoro) of \(state.totalPomodoros)")
                    .foregroundStyle(.secondary)
            }
            .font(.headline)
            .foregroundStyle(accent)

            Text(formatClock(remaining))
                .font(.system(size: 56, weight: .light, design: .rounded))
                .monospacedDigit()

            ProgressView(value: progress).tint(accent)

            dots

            if !model.music.nowPlaying.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "music.note")
                    Text(model.music.nowPlaying).lineLimit(1)
                    Spacer()
                    Button {
                        model.skipTrack()
                    } label: { Label("Next track", systemImage: "forward.fill").labelStyle(.iconOnly) }
                    .buttonStyle(.plain)
                    .help("Next track")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Button {
                    engine.togglePause()
                } label: {
                    Label(state.isRunning ? "Pause" : "Resume", systemImage: state.isRunning ? "pause.fill" : "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.space, modifiers: [])

                Button {
                    engine.skip()
                } label: { Label("Skip", systemImage: "forward.end.fill") }

                Button(role: .destructive) {
                    engine.reset()
                } label: { Label("Reset", systemImage: "stop.fill") }
            }
            .controlSize(.large)
        }
    }

    private var finished: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 44)).foregroundStyle(.green)
            Text("Session complete").font(.title3.weight(.semibold))
            Text("\(state.totalPomodoros) pomodoro\(state.totalPomodoros == 1 ? "" : "s") done. Nice work.")
                .foregroundStyle(.secondary)
            Button {
                engine.reset()
            } label: {
                Label("New Session", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
    }

    private var progress: Double {
        guard state.phaseDuration > 0 else { return 0 }
        return min(1, max(0, 1 - Double(remaining) / Double(state.phaseDuration)))
    }

    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(1...max(state.totalPomodoros, 1), id: \.self) { i in
                Circle()
                    .fill(i < state.currentPomodoro ? accent : (i == state.currentPomodoro ? accent.opacity(0.5) : Color.secondary.opacity(0.25)))
                    .frame(width: 8, height: 8)
            }
        }
    }
}
