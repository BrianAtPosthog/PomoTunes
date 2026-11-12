#if os(iOS)
import ActivityKit
import AppIntents
import PomoCore
import SwiftUI

/// The Live Activity's data: what the lock screen and Dynamic Island need to draw the session.
struct SessionActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var phase: Phase
        var isRunning: Bool
        var phaseEnd: Date?
        var remainingSeconds: Int
        var phaseDuration: Int
        var currentPomodoro: Int
        var totalPomodoros: Int
        var nowPlaying: String
        var taskTitle: String

        init(state: TimerState, nowPlaying: String) {
            phase = state.phase
            isRunning = state.isRunning
            phaseEnd = state.phaseEnd
            remainingSeconds = state.remainingSeconds
            phaseDuration = state.phaseDuration
            currentPomodoro = state.currentPomodoro
            totalPomodoros = state.totalPomodoros
            taskTitle = state.taskTitle ?? ""
            self.nowPlaying = nowPlaying
        }

        var phaseStart: Date? { phaseEnd.map { $0.addingTimeInterval(-Double(phaseDuration)) } }
    }

    var startedAt: Date
}

/// Buttons on the Live Activity run these in the app process.
struct TogglePauseIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Pause or resume"
    static var description = IntentDescription("Pauses or resumes the running PomoTunes session.")
    func perform() async throws -> some IntentResult {
        await LiveActivityCommands.shared.handle(.togglePause)
        return .result()
    }
}

struct SkipPhaseIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Skip phase"
    static var description = IntentDescription("Skips to the next phase of the PomoTunes session.")
    func perform() async throws -> some IntentResult {
        await LiveActivityCommands.shared.handle(.skip)
        return .result()
    }
}

/// Bridges intents (which don't know about the app's model) to whoever registers a handler.
@MainActor
final class LiveActivityCommands {
    enum Command { case togglePause, skip }
    static let shared = LiveActivityCommands()
    var handler: ((Command) -> Void)?
    func handle(_ command: Command) {
        NSLog("[live] intent %@ handler=%d", "\(command)", handler == nil ? 0 : 1)
        handler?(command)
    }
}
#endif
