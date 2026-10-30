import AppKit
import Foundation
import Observation
import PomoCore

/// Owns the players (focus music and break music) and maps timer phases onto them.
/// Players are created lazily and never torn down, so the web view is independent of the popover.
@MainActor @Observable
final class MusicController {
    @ObservationIgnored private var webPlayers: [Phase: WebPlayer] = [:]
    /// One controller for the one Spotify app, shared by focus and break picks.
    @ObservationIgnored private var spotifyPlayer: SpotifyAppPlayer?
    @ObservationIgnored private var ambientPlayer: AmbientPlayer?
    @ObservationIgnored private var libraryPlayer: LibraryPlayer?
    @ObservationIgnored private var focusPlayer: (any MusicPlayer)?
    @ObservationIgnored private var breakPlayer: (any MusicPlayer)?
    @ObservationIgnored private var reconcileTimer: Timer?

    private(set) var currentPhase: Phase = .idle
    private(set) var playing = false
    private(set) var nowPlaying = ""
    private(set) var status = ""
    /// Status of the player that should be silent right now (for diagnostics).
    private(set) var inactiveStatus = ""

    private var focusPick: MusicPick?
    private var breakPick: MusicPick?

    var hasFocusMusic: Bool { focusPick != nil }

    /// Called when a session starts.
    func prepare(focus: MusicPick?, breakPick: MusicPick?, loopSingleTrack: Bool) {
        focusPick = focus
        self.breakPick = breakPick
        // Quiet anything left over from a previous session before wiring up the new picks.
        for p in allPlayers { p.desiredPlaying = false; p.reconcile() }
        focusPlayer = nil
        breakPlayer = nil
        if let focus {
            let p = player(for: .focus, provider: focus.provider)
            p.loopSingleTrack = loopSingleTrack
            p.load(focus)
            focusPlayer = p
        }
        if let breakPick {
            let p = player(for: .shortBreak, provider: breakPick.provider)
            p.loopSingleTrack = loopSingleTrack
            p.load(breakPick)
            breakPlayer = p
        }
        startReconciling()
    }

    /// Phase change: focus music during focus; during breaks either the break pick or silence.
    func apply(phase: Phase) {
        setVolumeScale(1)
        currentPhase = phase
        playing = true
        setVolumeScale(1)
        pushState()
    }

    /// End-of-phase fade: scales the active player's volume (1 = normal).
    func setVolumeScale(_ scale: Float) {
        let active = currentPhase.isBreak && breakPick != nil ? breakPlayer : focusPlayer
        active?.setVolumeScale(scale)
    }

    func setPlaying(_ on: Bool) {
        playing = on
        if on { setVolumeScale(1) }
        pushState()
    }

    /// Session over: pause everything (the pages stay loaded so the next session starts fast).
    func stop() {
        setVolumeScale(1)
        currentPhase = .idle
        playing = false
        pushState()
        for p in allPlayers where p.desiredPlaying { p.desiredPlaying = false; p.reconcile() }
        stopReconciling()
        nowPlaying = ""
        status = ""
    }

    /// Brings up the YouTube Music window (to sign in or browse) or the Spotify app.
    func showPlayer(for provider: MusicProvider) {
        switch provider {
        case .youtubeMusic:
            (player(for: .focus, provider: .youtubeMusic) as? WebPlayer)?.openHome()
        case .spotify:
            SpotifyAppPlayer.activateApp()
        case .ambient, .library:
            break
        }
    }

    /// Next track on whichever player is active right now.
    func skipTrack() {
        let active = currentPhase.isBreak && breakPick != nil ? breakPlayer : focusPlayer
        active?.skipTrack()
    }

    func showActivePlayer() {
        let active = currentPhase.isBreak && breakPick != nil ? breakPlayer : focusPlayer
        (active ?? focusPlayer)?.show()
    }

    // MARK: Private

    private var allPlayers: [any MusicPlayer] {
        Array(webPlayers.values) as [any MusicPlayer] + (spotifyPlayer.map { [$0] } ?? []) + (ambientPlayer.map { [$0] } ?? []) + (libraryPlayer.map { [$0] } ?? [])
    }

    private func player(for phase: Phase, provider: MusicProvider) -> any MusicPlayer {
        switch provider {
        case .spotify:
            if let spotifyPlayer { return spotifyPlayer }
            let p = SpotifyAppPlayer()
            spotifyPlayer = p
            return p
        case .ambient:
            if let ambientPlayer { return ambientPlayer }
            let p = AmbientPlayer()
            ambientPlayer = p
            return p
        case .library:
            if let libraryPlayer { return libraryPlayer }
            let p = LibraryPlayer()
            libraryPlayer = p
            return p
        case .youtubeMusic:
            if let p = webPlayers[phase] { return p }
            let p = WebPlayer(title: phase == .shortBreak ? "PomoTunes – Break Music" : "PomoTunes – Music")
            webPlayers[phase] = p
            return p
        }
    }

    /// Exactly one player (the one for the current phase) may play; every other player is told
    /// to pause, once. Players are deduplicated first because focus and break can share the
    /// Spotify controller, and two controllers fighting over one app would pause/resume it in a
    /// loop. After that single pause the app lets go: see `reconcileTick`.
    private func pushState() {
        let activePick: MusicPick? = currentPhase == .focus ? focusPick : (currentPhase.isBreak ? breakPick : nil)
        let activePlayer: (any MusicPlayer)? = currentPhase == .focus ? focusPlayer : (currentPhase.isBreak ? breakPlayer : nil)
        var seen = Set<ObjectIdentifier>()
        for p in [focusPlayer, breakPlayer].compactMap({ $0 }) where seen.insert(ObjectIdentifier(p)).inserted {
            if let activePlayer, p === activePlayer, let activePick {
                p.load(activePick)          // no-op when that pick is already loaded
                p.desiredPlaying = playing
            } else {
                p.desiredPlaying = false
            }
            p.reconcile()
        }
    }

    private func startReconciling() {
        stopReconciling()
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.reconcileTick() }
        }
        RunLoop.main.add(t, forMode: .common)
        reconcileTimer = t
    }

    private func stopReconciling() {
        reconcileTimer?.invalidate()
        reconcileTimer = nil
    }

    /// Only players that are supposed to be playing get re-asserted. A player that is meant to be
    /// silent was told to pause exactly once in `pushState`; nagging it would fight the user
    /// (and, through Spotify Connect, whatever they started playing on their phone).
    private func reconcileTick() {
        if focusPlayer?.desiredPlaying == true { focusPlayer?.reconcile() }
        if breakPlayer?.desiredPlaying == true { breakPlayer?.reconcile() }
        let active = (currentPhase.isBreak && breakPick != nil) ? breakPlayer : focusPlayer
        nowPlaying = active?.nowPlaying ?? ""
        status = active?.lastStatus ?? ""
        let inactive = active === focusPlayer ? breakPlayer : focusPlayer
        inactiveStatus = inactive.map { "\($0.lastStatus)" } ?? "-"
    }

    /// A human-readable problem with the active player, or nil when things are fine.
    var problem: String? {
        switch status {
        case "asking-permission": return "Waiting for you to allow PomoTunes to control Spotify (check for a macOS dialog)."
        case "permission-denied": return "Spotify control was denied. Allow it in System Settings → Privacy & Security → Automation."
        case "spotify-not-installed": return "Spotify isn't installed."
        case "spotify-not-running", "launching": return "Starting Spotify…"
        case "load-failed": return "The player page failed to load. Check your connection."
        case "audio-error": return "Couldn't start the audio engine."
        default: return nil
        }
    }

    func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }
}
