import PomoCore
import SwiftUI

/// The menu bar popover: a glance at the session and four quick controls. Everything else lives
/// in the window.
struct PopoverView: View {
    @Environment(AppModel.self) private var model
    private var engine: PomodoroEngine { model.engine }
    private var state: TimerState { engine.state }
    private var accent: Color { Theme.accent(for: state.phase) }

    var body: some View {
        VStack(spacing: 12) {
            if engine.isActive { active } else if state.phase == .finished { finished } else { idle }
            HStack {
                Button { model.showMainWindow() } label: { Label("Open PomoTunes", systemImage: "macwindow") }
                    .buttonStyle(.plain).foregroundStyle(.secondary).font(.callout)
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }.buttonStyle(.plain).foregroundStyle(.secondary).font(.callout)
            }
        }
        .padding(14)
        .frame(width: 300)
    }

    private var active: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                ProgressRing(progress: engine.phaseProgress, accent: accent, lineWidth: 6) {
                    Text(formatClock(engine.remainingSeconds)).font(Theme.countdownFont(size: 20)).monospacedDigit()
                }
                .frame(width: 84, height: 84)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Label(state.phase.title, systemImage: state.phase.symbolName).foregroundStyle(accent).font(.headline)
                        if !state.isRunning { Pill(text: "Paused") }
                    }
                    Text("\(state.currentPomodoro) of \(state.totalPomodoros)").font(.subheadline).foregroundStyle(.secondary)
                    if let task = state.taskTitle, !task.isEmpty { Text(task).font(.callout).lineLimit(1) }
                    if !model.music.nowPlaying.isEmpty {
                        Label(model.music.nowPlaying, systemImage: "music.note").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            if let problem = model.music.problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill").font(.caption2).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Button { engine.togglePause() } label: {
                    Label(state.isRunning ? "Pause" : "Resume", systemImage: state.isRunning ? "pause.fill" : "play.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(accent).keyboardShortcut(.space, modifiers: [])
                Button { engine.skip() } label: { Image(systemName: "forward.end.fill") }
                    .help(state.phase == .focus ? "Jump to the break" : "Jump to the next focus")
                Button { model.skipTrack() } label: { Image(systemName: "forward.fill") }
                    .help("Next track")
                    .disabled(model.music.nowPlaying.isEmpty)
                Button(role: .destructive) { engine.reset() } label: { Image(systemName: "stop.fill") }
                    .help("End the session")
            }
            .controlSize(.large)
        }
    }

    private var idle: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "timer").font(.title).foregroundStyle(Theme.accent(for: .focus))
                VStack(alignment: .leading, spacing: 2) {
                    Text("No session").font(.headline)
                    Text("\(engine.config.focusMinutes) / \(engine.config.breakMinutes) × \(engine.config.pomodoroCount)").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            Button {
                model.startSession()
            } label: { Label("Start with last settings", systemImage: "play.fill").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).tint(Theme.accent(for: .focus)).controlSize(.large)
        }
    }

    private var finished: some View {
        VStack(spacing: 10) {
            Label("Session complete", systemImage: "checkmark.circle.fill").font(.headline).foregroundStyle(Theme.accent(for: .finished))
            Button { engine.reset() } label: { Label("New session", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).tint(Theme.accent(for: .finished)).controlSize(.large)
        }
    }
}
