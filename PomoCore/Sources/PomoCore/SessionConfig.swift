import Foundation

/// What the user picks before starting. Persisted so the next session starts from the same choices.
public struct SessionConfig: Codable, Equatable, Sendable {
    public var focusMinutes = 25
    public var breakMinutes = 5
    public var pomodoroCount = 4
    public var focusPickID: UUID?
    /// nil means "pause the focus music during breaks".
    public var breakPickID: UUID?
    public var loopSingleTrack = true

    public static let focusRange = 1...120
    public static let breakRange = 1...60
    public static let countRange = 1...16

    private static let key = "sessionConfig"

    public init() {}

    public var focusSeconds: Int { focusMinutes * 60 }
    public var breakSeconds: Int { breakMinutes * 60 }

    /// Total session length in minutes (no break after the last pomodoro).
    public var totalMinutes: Int { focusMinutes * pomodoroCount + breakMinutes * max(0, pomodoroCount - 1) }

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
