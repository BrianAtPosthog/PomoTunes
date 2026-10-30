import AppKit
import Foundation
import PomoCore

/// Drives the Spotify desktop app with Apple Events (the same thing AppleScript uses).
/// No web sign-in or DRM involved: Spotify itself does the playing, this just presses the buttons.
/// Needs the `com.apple.security.automation.apple-events` entitlement plus the sandbox
/// exception for com.spotify.client, and macOS asks the user once to allow it.
///
/// All Apple Events run on a background queue: the first one blocks until the user answers the
/// permission dialog, and even routine ones take a few milliseconds we'd rather keep off the UI.
@MainActor
final class SpotifyAppPlayer: MusicPlayer {
    static let bundleID = "com.spotify.client"

    static var appURL: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) }
    static var isInstalled: Bool { appURL != nil }
    static var runningApp: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
    }

    private(set) var pick: MusicPick?
    var desiredPlaying = false {
        didSet { if oldValue && !desiredPlaying { pauseWanted = true } }
    }
    var loopSingleTrack = true
    private(set) var nowPlaying = ""
    private(set) var lastStatus = "idle"

    /// e.g. "spotify:track:4uLU6hMCjMI75M1A2tKUQC"
    private var uri: String?
    /// Set once we've told Spotify to play our URI, so a later "paused" means resume, not restart.
    private var started = false
    private var pausedTrackID: String?
    /// The track Spotify actually played for our URI (it may substitute a regional variant with a
    /// different ID), so looping compares against what Spotify chose, not the link.
    private var ownTrackID: String?
    private var launchRequested = false
    private var inFlight = false
    /// Bumped whenever the pick changes so results from a step about the old pick are ignored.
    private var generation = 0
    private let verbose = ProcessInfo.processInfo.environment["POMOTUNES_LOG"] != nil
    private let queue = DispatchQueue(label: "PomoTunes.SpotifyAppPlayer", qos: .userInitiated)

    func load(_ newPick: MusicPick?) {
        guard let newPick, newPick.provider == .spotify else { return }
        if pick?.url != newPick.url {
            pick = newPick
            uri = Self.uri(for: newPick.url)
            started = false
            pausedTrackID = nil
            ownTrackID = nil
            nowPlaying = ""
            generation += 1
            if verbose { print("[spotify] load \(uri ?? "?")") }
        }
        launchIfNeeded()
    }

    func show() { Self.activateApp() }

    func skipTrack() {
        queue.async {
            var status = ""
            Self.run("tell application \"Spotify\" to next track", status: &status)
        }
    }

    @ObservationIgnored private var baseVolume: Int?

    /// Scales Spotify's own volume, remembering the user's level and restoring it at scale 1.
    func setVolumeScale(_ scale: Float) {
        guard Self.runningApp != nil else { return }
        let s = max(0, min(1, scale))
        let base = baseVolume
        if s >= 0.999 { baseVolume = nil } else if baseVolume == nil { baseVolume = -1 }   // -1: read it on the queue
        queue.async { [weak self] in
            var status = ""
            var level = base ?? -1
            if level < 0 {
                let out = Self.run("tell application \"Spotify\" to sound volume as text", status: &status) ?? ""
                level = Int(out) ?? 100
                DispatchQueue.main.async { MainActor.assumeIsolated { if self?.baseVolume == -1 { self?.baseVolume = level } } }
            }
            let target = s >= 0.999 ? level : Int(Float(level) * s)
            Self.run("tell application \"Spotify\" to set sound volume to \(target)", status: &status)
        }
    }

    static func activateApp() {
        guard let url = appURL else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config)
    }

    /// Set when playback was just switched off; cleared once the single pause has been sent.
    @ObservationIgnored private var pauseWanted = false

    func reconcile() {
        guard let uri else { return }
        // Hands-off rule: while we don't want music, send a single pause and then leave Spotify
        // alone (the user may be playing something else, possibly on another device).
        if !desiredPlaying && !pauseWanted { return }
        guard !inFlight else { return }   // a pending pause is retried when the step completes
        if !desiredPlaying { pauseWanted = false }
        guard Self.isInstalled else { lastStatus = "spotify-not-installed"; return }
        guard let app = Self.runningApp else {
            if desiredPlaying { launchIfNeeded(); lastStatus = "launching" } else { lastStatus = "spotify-not-running" }
            return
        }
        // Sending events to an app that is still launching blocks until it's ready; wait instead.
        guard app.isFinishedLaunching else { lastStatus = "launching"; return }

        let input = StepInput(uri: uri, want: desiredPlaying, isSingle: pick?.isSingleTrack ?? true,
                              loop: loopSingleTrack, started: started, pausedTrackID: pausedTrackID, ownTrackID: ownTrackID)
        inFlight = true
        if lastStatus == "idle" { lastStatus = "asking-permission" }   // first call may wait on the consent dialog
        let gen = generation
        queue.async {
            let result = Self.step(input)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.inFlight = false
                    if self.verbose { print("[spotify] gen=\(gen)/\(self.generation) want=\(input.want) uri=\(input.uri) -> \(result.status) started=\(result.started) now=\(result.nowPlaying)") }
                    defer { if self.pauseWanted && !self.desiredPlaying { self.reconcile() } }   // deliver a pause that arrived mid-step
                    guard gen == self.generation else { return }   // stale: the pick changed meanwhile
                    self.lastStatus = result.status
                    self.nowPlaying = result.nowPlaying
                    self.started = result.started
                    self.pausedTrackID = result.pausedTrackID
                    self.ownTrackID = result.ownTrackID
                }
            }
        }
    }

    // MARK: Private

    private func launchIfNeeded() {
        guard Self.runningApp == nil, !launchRequested, let url = Self.appURL else { return }
        launchRequested = true
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        config.hides = true   // start it in the background; the user can bring it up with Open Player
        NSWorkspace.shared.openApplication(at: url, configuration: config) { [weak self] _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.launchRequested = false } }
        }
    }

    private struct StepInput {
        var uri: String; var want: Bool; var isSingle: Bool; var loop: Bool
        var started: Bool; var pausedTrackID: String?; var ownTrackID: String?
    }
    private struct StepResult {
        var status: String; var nowPlaying: String; var started: Bool; var pausedTrackID: String?; var ownTrackID: String?
    }
    private struct Info { var state: String; var repeating: Bool; var trackID: String; var name: String; var artist: String }

    /// One reconcile pass, run off the main thread. Pure function of its input plus Spotify's state.
    nonisolated private static func step(_ i: StepInput) -> StepResult {
        var status = ""
        var started = i.started
        var pausedTrackID = i.pausedTrackID
        var ownTrackID = i.ownTrackID
        guard let info = query(status: &status) else {
            return StepResult(status: status, nowPlaying: "", started: started, pausedTrackID: pausedTrackID, ownTrackID: ownTrackID)
        }
        let nowPlaying = info.name.isEmpty ? "" : (info.artist.isEmpty ? info.name : "\(info.name) · \(info.artist)")
        let trackID = info.trackID

        if i.want {
            if !started {
                // A pick that hasn't been started yet (new session, or the break/focus playlist just
                // changed) must be queued even if Spotify is already playing something else.
                run("tell application \"Spotify\" to play track \"\(i.uri)\"", status: &status)
                started = true
                ownTrackID = nil
                if status.isEmpty { status = "play" }
            } else if info.state == "playing" {
                if started, ownTrackID == nil, !trackID.isEmpty {
                    ownTrackID = trackID   // whatever Spotify chose for our link is "our" track
                }
                if i.isSingle, i.loop, let own = ownTrackID, trackID != own {
                    // Spotify moved on to something else (autoplay); bring our track back.
                    run("tell application \"Spotify\" to play track \"\(i.uri)\"", status: &status)
                    ownTrackID = nil
                    if status.isEmpty { status = "requeue" }
                } else if !i.isSingle, !info.repeating {
                    run("tell application \"Spotify\" to set repeating to true", status: &status)
                    if status.isEmpty { status = "repeat" }
                } else {
                    status = "playing"
                }
            } else {
                let canResume = started && (trackID == pausedTrackID || (i.isSingle && trackID == ownTrackID))
                if canResume {
                    run("tell application \"Spotify\" to play", status: &status)
                } else {
                    run("tell application \"Spotify\" to play track \"\(i.uri)\"", status: &status)
                    started = true
                    ownTrackID = nil
                }
                if status.isEmpty { status = "play" }
            }
        } else {
            if info.state == "playing" {
                pausedTrackID = trackID
                run("tell application \"Spotify\" to pause", status: &status)
                if status.isEmpty { status = "pause" }
            } else {
                status = "paused"
            }
        }
        return StepResult(status: status, nowPlaying: nowPlaying, started: started, pausedTrackID: pausedTrackID, ownTrackID: ownTrackID)
    }

    nonisolated private static func query(status: inout String) -> Info? {
        let script = """
        tell application "Spotify"
            set s to player state as text
            set r to repeating as text
            set t to ""
            set n to ""
            set a to ""
            try
                set t to id of current track
                set n to name of current track
                set a to artist of current track
            end try
            return s & "|" & r & "|" & t & "|" & n & "|" & a
        end tell
        """
        guard let out = run(script, status: &status) else { return nil }
        let p = out.components(separatedBy: "|")
        guard p.count >= 5 else { status = "bad-reply"; return nil }
        return Info(state: p[0], repeating: p[1] == "true", trackID: p[2], name: p[3], artist: p[4])
    }

    /// Runs AppleScript source; on failure sets `status` to a short error tag and returns nil.
    @discardableResult
    nonisolated private static func run(_ source: String, status: inout String) -> String? {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { status = "bad-script"; return nil }
        let result = script.executeAndReturnError(&error)
        if let error {
            let code = error[NSAppleScript.errorNumber] as? Int ?? 0
            status = code == -1743 ? "permission-denied" : "error-\(code)"
            return nil
        }
        return result.stringValue ?? ""
    }

    /// open.spotify.com/track/ID → spotify:track:ID
    static func uri(for url: URL) -> String? {
        let parts = url.path.split(separator: "/").map(String.init)
        guard parts.count >= 2 else { return nil }
        return "spotify:\(parts[0]):\(parts[1])"
    }
}
