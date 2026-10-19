import PomoCore
import SwiftUI

/// What shows in the menu bar: an icon when idle, the countdown while a session runs.
struct MenuBarLabel: View {
    let engine: PomodoroEngine

    var body: some View {
        let state = engine.state
        switch state.phase {
        case .idle:
            Image(systemName: "timer")
        case .finished:
            Image(systemName: "checkmark.circle")
        case .focus, .shortBreak, .longBreak:
            HStack(spacing: 4) {
                Image(systemName: state.isRunning ? state.phase.symbolName : "pause.fill")
                Text(formatClock(engine.remainingSeconds)).monospacedDigit()
            }
        }
    }
}
