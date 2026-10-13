import Foundation

/// Something the timer can press play and pause on. Two implementations: the embedded web
/// player (YouTube Music) and the Spotify desktop app driven with Apple Events.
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
    /// Brings the player's UI forward (the web window, or the Spotify app).
    func show()
}
