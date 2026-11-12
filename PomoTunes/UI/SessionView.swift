import PomoCore
import SwiftUI

/// The running (or finished) session: countdown inside a progress ring, phase, controls.
struct SessionView: View {
    @Environment(AppModel.self) private var model
    private var engine: PomodoroEngine { model.engine }
    /// For previews/snapshots: show this state instead of the engine's.
    var previewState: TimerState?

    private var state: TimerState { previewState ?? engine.state }
    private var remaining: Int { previewState?.remaining() ?? engine.remainingSeconds }
    private var progress: Double { previewState?.progress() ?? engine.phaseProgress }
    private var accent: Color { Theme.accent(for: state.phase) }
    @State private var skippedBreathingAt: Date?

    private var breathing: BreathingWindow? {
        guard previewState == nil else { return nil }
        let window = BreathingWindow.current(state: state, style: engine.config.breathing, seconds: engine.config.breathingSeconds, now: engine.now)
        if let window, skippedBreathingAt == window.start { return nil }
        return window
    }

    var body: some View {
        VStack(spacing: 16) {
            if state.phase == .finished { finished } else { active }
            FooterBar()
        }
        .padding(16)
    }

    private var active: some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                Label(state.phase.title, systemImage: state.phase.symbolName)
                    .font(.headline)
                    .foregroundStyle(accent)
                if !state.isRunning { Pill(text: "Paused") }
                Spacer()
                Text("\(state.currentPomodoro) of \(state.totalPomodoros)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            if let breathing {
                BreathingView(window: breathing, accent: accent) { skippedBreathingAt = breathing.start }
                    .frame(width: 210, height: 240)
            } else {
                ProgressRing(progress: progress, accent: accent, lineWidth: 11) {
                    VStack(spacing: 2) {
                        Text(formatClock(remaining))
                            .font(Theme.countdownFont(size: 52))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text(state.isRunning ? "remaining" : "paused")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 190, height: 190)
                .padding(.vertical, 2)
            }

            PomodoroDots(current: state.currentPomodoro, total: state.totalPomodoros, phase: state.phase, accent: accent)

            if let title = state.taskTitle, !title.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checklist").foregroundStyle(accent)
                    Text(title).lineLimit(1)
                }
                .font(.callout)
            }

            nowPlaying

            HStack(spacing: 10) {
                Button {
                    engine.togglePause()
                } label: {
                    Label(state.isRunning ? "Pause" : "Resume", systemImage: state.isRunning ? "pause.fill" : "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .keyboardShortcut(.space, modifiers: [])

                Button {
                    engine.skip()
                } label: { Label("Skip", systemImage: "forward.end.fill") }
                    .help("Skip to the next phase")

                Button(role: .destructive) {
                    engine.reset()
                } label: { Image(systemName: "stop.fill") }
                    .help("End the session")
            }
            .controlSize(.large)
        }
    }

    @ViewBuilder private var nowPlaying: some View {
        let title = model.music.nowPlaying
        if let problem = model.music.problem {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                Text(problem).font(.caption)
                Spacer()
                if model.music.status == "permission-denied" {
                    Button("Open Settings") { model.music.openAutomationSettings() }
                        .font(.caption).buttonStyle(.link)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(.yellow.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        HStack(spacing: 8) {
            Image(systemName: "music.note")
                .foregroundStyle(accent)
            Text(title.isEmpty ? (state.phase.isBreak ? "Music paused" : "No music") : title)
                .lineLimit(1)
                .foregroundStyle(title.isEmpty ? .secondary : .primary)
            Spacer()
            if !title.isEmpty {
                Button {
                    model.skipTrack()
                } label: { Image(systemName: "forward.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Next track")
            }
        }
        .font(.callout)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var finished: some View {
        VStack(spacing: 14) {
            ProgressRing(progress: 1, accent: accent, lineWidth: 11) {
                Image(systemName: "checkmark")
                    .font(.system(size: 48, weight: .semibold))
                    .foregroundStyle(accent)
            }
            .frame(width: 150, height: 150)
            Text("Session complete").font(.title3.weight(.semibold))
            Text("\(state.totalPomodoros) pomodoro\(state.totalPomodoros == 1 ? "" : "s") done. Nice work.")
                .foregroundStyle(.secondary)
            Button {
                engine.reset()
            } label: {
                Label("New Session", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(accent)
            .controlSize(.large)
        }
    }
}
