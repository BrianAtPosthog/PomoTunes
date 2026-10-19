import Foundation
import PomoCore

/// Messages between the iPhone and the Watch (and later any synced device).
enum SyncCommand: String, Codable {
    case pause, resume, skip, reset, skipTrack
}

/// Everything a remote screen needs to draw the session.
struct SessionSnapshot: Codable, Equatable {
    var state: TimerState
    var nowPlaying: String
    var breathing: BreathingStyle? = nil
    var breathingSeconds: Int = 60
    var countdownDings: Bool = true

    static let key = "snapshot"

    func encoded() -> [String: Any] {
        guard let data = try? JSONEncoder().encode(self) else { return [:] }
        return [Self.key: data]
    }

    static func decode(_ dict: [String: Any]) -> SessionSnapshot? {
        guard let data = dict[key] as? Data else { return nil }
        return try? JSONDecoder().decode(SessionSnapshot.self, from: data)
    }
}
