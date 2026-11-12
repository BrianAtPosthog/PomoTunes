import Foundation

/// What the user picks before starting. Persisted so the next session starts from the same choices.
public struct SessionConfig: Codable, Equatable, Sendable {
    public var focusMinutes = 25
    public var breakMinutes = 5
    public var pomodoroCount = 4
    /// Long breaks: every `longBreakEvery` pomodoros the break is `longBreakMinutes` long.
    /// 0 turns long breaks off.
    public var longBreakEvery = 0
    public var longBreakMinutes = 15
    /// Guided breathing at the start of each break (nil = off).
    public var breathing: BreathingStyle?
    public var breathingSeconds = 60
    /// A tick each second for the last 10 seconds of every phase, with a brighter final ding.
    public var countdownDings = true
    /// Fade the music out over the last 10 seconds of every phase.
    public var fadeMusicAtEnd = true
    /// Turn on Do Not Disturb (via a Shortcut on the Mac) for every focus phase.
    public var dndDuringFocus = true
    /// Mac only: keep an icon in the Dock even when the window is closed.
    public var showDockIcon = false
    public var focusPickID: UUID?
    /// nil means "pause the focus music during breaks".
    public var breakPickID: UUID?
    public var loopSingleTrack = true

    public static let focusRange = 1...120
    public static let breakRange = 1...60
    public static let countRange = 1...16
    public static let longBreakEveryRange = 0...8
    public static let longBreakRange = 5...60
    public static let breathingSecondsOptions = [30, 60, 90, 120]

    private static let key = "sessionConfig"

    public init() {}

    public var focusSeconds: Int { focusMinutes * 60 }
    public var breakSeconds: Int { breakMinutes * 60 }
    public var longBreakSeconds: Int { longBreakMinutes * 60 }

    /// Whether the break after pomodoro `n` (1-based) is a long one.
    public func isLongBreak(afterPomodoro n: Int) -> Bool {
        longBreakEvery > 0 && n % longBreakEvery == 0
    }

    /// Total session length in minutes (no break after the last pomodoro).
    public var totalMinutes: Int {
        var total = focusMinutes * pomodoroCount
        for n in 1..<max(pomodoroCount, 1) {
            total += isLongBreak(afterPomodoro: n) ? longBreakMinutes : breakMinutes
        }
        return total
    }

    public static func load(from defaults: UserDefaults = .standard) -> SessionConfig {
        guard let data = defaults.data(forKey: key),
              let config = try? JSONDecoder().decode(SessionConfig.self, from: data) else { return SessionConfig() }
        return config
    }

    public func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.key)
        }
    }
}

/// Guided breathing patterns shown at the start of a break.
public enum BreathingStyle: String, Codable, CaseIterable, Sendable {
    /// 4 in, 4 hold, 4 out, 4 hold: traced around a square.
    case box
    /// 5 in/out pairs traced around a five-pointed star, with short holds at the points.
    case star

    public var title: String {
        switch self {
        case .box: return "Box breathing"
        case .star: return "Star breathing"
        }
    }

    /// One full cycle as (cue, seconds) steps.
    public var steps: [(cue: String, seconds: Int)] {
        switch self {
        case .box: return [("Breathe in", 4), ("Hold", 4), ("Breathe out", 4), ("Hold", 4)]
        case .star: return [("Breathe in", 4), ("Hold", 1), ("Breathe out", 4), ("Hold", 1)]
        }
    }

    public var cycleSeconds: Int { steps.reduce(0) { $0 + $1.seconds } }
}
