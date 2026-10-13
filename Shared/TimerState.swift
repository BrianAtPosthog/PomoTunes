import Foundation

enum Phase: String, Codable {
    case idle
    case focus
    case shortBreak = "break"
    case finished

    var title: String {
        switch self {
        case .idle: return "Ready"
        case .focus: return "Focus"
        case .shortBreak: return "Break"
        case .finished: return "Done"
        }
    }

    var symbolName: String {
        switch self {
        case .idle: return "timer"
        case .focus: return "timer"
        case .shortBreak: return "cup.and.saucer.fill"
        case .finished: return "checkmark.circle.fill"
        }
    }
}

/// The snapshot of the timer that the app writes and the widget reads.
/// While running, the widget counts down to `phaseEnd` on its own (no per-second refresh).
struct TimerState: Codable, Equatable {
    var phase: Phase = .idle
    /// False when paused, idle, or finished.
    var isRunning = false
    /// The moment the current phase ends. Only meaningful while `isRunning`.
    var phaseEnd: Date?
    /// Seconds left, captured when pausing (or 0 when idle/finished).
    var remainingSeconds = 0
    /// Full length of the current phase in seconds, for progress bars.
    var phaseDuration = 0
    /// 1-based index of the current pomodoro.
    var currentPomodoro = 0
    var totalPomodoros = 0
    var updatedAt = Date()

    static let storageKey = "timerState"

    var isActive: Bool { phase == .focus || phase == .shortBreak }

    func remaining(at date: Date = Date()) -> Int {
        if isRunning, let end = phaseEnd {
            return max(0, Int(end.timeIntervalSince(date).rounded(.up)))
        }
        return remainingSeconds
    }

    /// Start of the current phase, derived for self-updating progress views.
    var phaseStart: Date? {
        guard let end = phaseEnd else { return nil }
        return end.addingTimeInterval(-Double(phaseDuration))
    }

    static func load(from defaults: UserDefaults = AppGroup.defaults) -> TimerState {
        guard let data = defaults.data(forKey: storageKey),
              let state = try? JSONDecoder().decode(TimerState.self, from: data) else { return TimerState() }
        return state
    }

    func save(to defaults: UserDefaults = AppGroup.defaults) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }

    /// Sample state for widget previews and placeholders.
    static var preview: TimerState {
        TimerState(phase: .focus, isRunning: true, phaseEnd: Date().addingTimeInterval(14 * 60 + 32),
                   remainingSeconds: 0, phaseDuration: 25 * 60, currentPomodoro: 2, totalPomodoros: 4)
    }
}

/// "mm:ss" (or "h:mm:ss" past an hour).
func formatClock(_ seconds: Int) -> String {
    let s = max(0, seconds)
    if s >= 3600 { return String(format: "%d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60) }
    return String(format: "%02d:%02d", s / 60, s % 60)
}
