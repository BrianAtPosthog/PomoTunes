import PomoCore
import SwiftUI

struct SessionScreen: View {
    @Environment(PhoneModel.self) private var model
    private var engine: PomodoroEngine { model.engine }
    private var state: TimerState { engine.state }
    private var accent: Color { Theme.accent(for: state.phase) }
    @State private var skippedBreathingAt: Date?

    private var breathing: BreathingWindow? {
        let window = BreathingWindow.current(state: state, style: engine.config.breathing, seconds: engine.config.breathingSeconds, now: engine.now)
        if let window, skippedBreathingAt == window.start { return nil }
        return window
    }

    var body: some View {
        VStack(spacing: 28) {
            Spacer(minLength: 0)
            if state.phase == .finished { finished } else { active }
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .onChange(of: engine.now) { _, _ in model.refreshNowPlaying() }
    }

    private var active: some View {
        VStack(spacing: 24) {
            HStack(spacing: 8) {
                Label(state.phase.title, systemImage: state.phase.symbolName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(accent)
                if !state.isRunning { Pill(text: "Paused") }
            }

            if let breathing {
                BreathingView(window: breathing, accent: accent) { skippedBreathingAt = breathing.start }
                    .frame(width: 300, height: 340)
            } else {
                ProgressRing(progress: engine.phaseProgress, accent: accent, lineWidth: 16) {
                    VStack(spacing: 4) {
                        Text(formatClock(engine.remainingSeconds))
                            .font(Theme.countdownFont(size: 72))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text("Pomodoro \(state.currentPomodoro) of \(state.totalPomodoros)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 280, height: 280)
            }

            PomodoroDots(current: state.currentPomodoro, total: state.totalPomodoros, phase: state.phase, accent: accent, size: 10)

            if let title = state.taskTitle, !title.isEmpty {
                Label(title, systemImage: "checklist").font(.callout).lineLimit(1)
            }

            HStack(spacing: 10) {
                Image(systemName: "music.note").foregroundStyle(accent)
                Text(model.nowPlaying.isEmpty ? "No music" : model.nowPlaying)
                    .lineLimit(1)
                    .foregroundStyle(model.nowPlaying.isEmpty ? .secondary : .primary)
                Spacer()
                if !model.nowPlaying.isEmpty {
                    Button { model.skipTrack() } label: { Image(systemName: "forward.fill") }
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            HStack(spacing: 12) {
                Button {
                    engine.togglePause()
                } label: {
                    Label(state.isRunning ? "Pause" : "Resume", systemImage: state.isRunning ? "pause.fill" : "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)

                Button { engine.skip() } label: {
                    Image(systemName: "forward.end.fill").padding(.vertical, 8).padding(.horizontal, 6)
                }
                .buttonStyle(.bordered)
                .tint(accent)

                Button(role: .destructive) { engine.reset() } label: {
                    Image(systemName: "stop.fill").padding(.vertical, 8).padding(.horizontal, 6)
                }
                .buttonStyle(.bordered)
                .tint(accent)
            }
            .controlSize(.large)
        }
    }

    private var finished: some View {
        VStack(spacing: 20) {
            ProgressRing(progress: 1, accent: accent, lineWidth: 16) {
                Image(systemName: "checkmark").font(.system(size: 64, weight: .semibold)).foregroundStyle(accent)
            }
            .frame(width: 220, height: 220)
            Text("Session complete").font(.title2.weight(.semibold))
            Text("\(state.totalPomodoros) pomodoro\(state.totalPomodoros == 1 ? "" : "s") done. Nice work.")
                .foregroundStyle(.secondary)
            Button { engine.reset() } label: {
                Label("New Session", systemImage: "arrow.counterclockwise").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .tint(accent)
            .controlSize(.large)
        }
    }
}
