import Foundation

/// What the user picks before starting. Persisted so the next session starts from the same choices.
struct SessionConfig: Codable, Equatable {
    var focusMinutes = 25
    var breakMinutes = 5
    var pomodoroCount = 4
    var focusPickID: UUID?
    /// nil means "pause the focus music during breaks".
    var breakPickID: UUID?
    var loopSingleTrack = true

    static let focusRange = 1...120
    static let breakRange = 1...60
    static let countRange = 1...16

    private static let key = "sessionConfig"

    static func load() -> SessionConfig {
        guard let data = UserDefaults.standard.data(forKey: key),
              let config = try? JSONDecoder().decode(SessionConfig.self, from: data) else { return SessionConfig() }
        return config
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
