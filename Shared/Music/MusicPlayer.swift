import Foundation
import PomoCore

/// Something the timer can press play and pause on. Implementations: the embedded web player
/// (YouTube Music), the Spotify desktop app driven with Apple Events, and the built-in ambient
/// sound generator.
@MainActor
protocol MusicPlayer: AnyObject {
    /// What the timer wants right now. `reconcile()` pushes it to the real player.
    var desiredPlaying: Bool { get set }
    var loopSingleTrack: Bool { get set }
    var nowPlaying: String { get }
    /// Short machine-readable state for the popover and logs ("playing", "paused", ...).
    var lastStatus: String { get }
    func load(_ pick: MusicPick?)
    /// Re-asserts play/pause/repeat. Called on phase changes and every couple of seconds.
    func reconcile()
    /// Jumps to the next track (or the next ambient sound).
    func skipTrack()
    /// Scales the player's volume: 1 = the user's own level, 0 = silent. Used for the end-of-phase fade.
    func setVolumeScale(_ scale: Float)
    /// Brings the player's UI forward (the web window, or the Spotify app).
    func show()
}
