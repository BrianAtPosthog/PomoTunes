import Foundation

public enum Phase: String, Codable, Sendable {
    case idle
    case focus
    case shortBreak = "break"
    case longBreak
    case finished

    public var title: String {
        switch self {
        case .idle: return "Ready"
        case .focus: return "Focus"
        case .shortBreak: return "Break"
        case .longBreak: return "Long break"
        case .finished: return "Done"
        }
    }

    public var symbolName: String {
        switch self {
        case .idle: return "timer"
        case .focus: return "timer"
        case .shortBreak: return "cup.and.saucer.fill"
        case .longBreak: return "figure.walk"
        case .finished: return "checkmark.circle.fill"
        }
    }

    /// True for both kinds of break.
    public var isBreak: Bool { self == .shortBreak || self == .longBreak }
}

/// The snapshot of the timer that the app writes and widgets (and, later, other devices) read.
/// While running, readers count down to `phaseEnd` on their own; no per-second refresh needed.
public struct TimerState: Codable, Equatable, Sendable {
    public var phase: Phase = .idle
    /// False when paused, idle, or finished.
    public var isRunning = false
    /// The moment the current phase ends. Only meaningful while `isRunning`.
    public var phaseEnd: Date?
    /// Seconds left, captured when pausing (or 0 when idle/finished).
    public var remainingSeconds = 0
    /// Full length of the current phase in seconds, for progress rings.
    public var phaseDuration = 0
    /// 1-based index of the current pomodoro.
    public var currentPomodoro = 0
    public var totalPomodoros = 0
    public var updatedAt = Date()
    /// The task this session is running against, if any (shown on every screen).
    public var taskID: Int64?
    public var taskTitle: String?

    public static let storageKey = "timerState"

    public init(phase: Phase = .idle, isRunning: Bool = false, phaseEnd: Date? = nil, remainingSeconds: Int = 0,
                phaseDuration: Int = 0, currentPomodoro: Int = 0, totalPomodoros: Int = 0, updatedAt: Date = Date(),
                taskID: Int64? = nil, taskTitle: String? = nil) {
        self.phase = phase
        self.isRunning = isRunning
        self.phaseEnd = phaseEnd
        self.remainingSeconds = remainingSeconds
        self.phaseDuration = phaseDuration
        self.currentPomodoro = currentPomodoro
        self.totalPomodoros = totalPomodoros
        self.updatedAt = updatedAt
        self.taskID = taskID
        self.taskTitle = taskTitle
    }

    public var isActive: Bool { phase == .focus || phase.isBreak }

    public func remaining(at date: Date = Date()) -> Int {
        if isRunning, let end = phaseEnd {
            return max(0, Int(end.timeIntervalSince(date).rounded(.up)))
        }
        return remainingSeconds
    }

    /// 0...1 progress through the current phase.
    public func progress(at date: Date = Date()) -> Double {
        guard phaseDuration > 0 else { return 0 }
        return min(1, max(0, 1 - Double(remaining(at: date)) / Double(phaseDuration)))
    }

    /// Start of the current phase, derived for self-updating progress views.
    public var phaseStart: Date? {
        guard let end = phaseEnd else { return nil }
        return end.addingTimeInterval(-Double(phaseDuration))
    }

    public static func load(from defaults: UserDefaults = AppGroup.defaults) -> TimerState {
        guard let data = defaults.data(forKey: storageKey),
              let state = try? JSONDecoder().decode(TimerState.self, from: data) else { return TimerState() }
        return state
    }

    public func save(to defaults: UserDefaults = AppGroup.defaults) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }

    /// Sample state for previews and placeholders.
    public static var preview: TimerState {
        TimerState(phase: .focus, isRunning: true, phaseEnd: Date().addingTimeInterval(14 * 60 + 32),
                   remainingSeconds: 0, phaseDuration: 25 * 60, currentPomodoro: 2, totalPomodoros: 4)
    }
}

/// "mm:ss" (or "h:mm:ss" past an hour).
public func formatClock(_ seconds: Int) -> String {
    let s = max(0, seconds)
    if s >= 3600 { return String(format: "%d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60) }
    return String(format: "%02d:%02d", s / 60, s % 60)
}
