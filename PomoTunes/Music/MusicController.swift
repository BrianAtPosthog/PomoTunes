import AppKit
import Foundation
import Observation

/// Owns the two web players (focus music and break music) and maps timer phases onto them.
/// Players are created lazily and never torn down, so the web view is independent of the popover.
@MainActor @Observable
final class MusicController {
    @ObservationIgnored private var focusPlayer: WebPlayer?
    @ObservationIgnored private var breakPlayer: WebPlayer?
    @ObservationIgnored private var reconcileTimer: Timer?

    private(set) var currentPhase: Phase = .idle
    private(set) var playing = false
    private(set) var nowPlaying = ""
    private(set) var status = ""

    private var focusPick: MusicPick?
    private var breakPick: MusicPick?

    var hasFocusMusic: Bool { focusPick != nil }

    /// Called when a session starts.
    func prepare(focus: MusicPick?, breakPick: MusicPick?, loopSingleTrack: Bool) {
        focusPick = focus
        self.breakPick = breakPick
        if let focus {
            let p = player(for: .focus)
            p.loopSingleTrack = loopSingleTrack
            p.load(focus)
        }
        if let breakPick {
            let p = player(for: .shortBreak)
            p.loopSingleTrack = loopSingleTrack
            p.load(breakPick)
        }
        startReconciling()
    }

    /// Phase change: focus music during focus; during breaks either the break pick or silence.
    func apply(phase: Phase) {
        currentPhase = phase
        playing = true
        pushState()
    }

    func setPlaying(_ on: Bool) {
        playing = on
        pushState()
    }

    /// Session over: pause everything (the pages stay loaded so the next session starts fast).
    func stop() {
        currentPhase = .idle
        playing = false
        pushState()
        stopReconciling()
        nowPlaying = ""
        status = ""
    }

    /// Shows the player window for the given provider so the user can sign in or browse.
    func showPlayer(for provider: MusicProvider) {
        let p = focusPlayer ?? player(for: .focus)
        p.openHome(provider)
    }

    func showActivePlayer() {
        let active = currentPhase == .shortBreak && breakPick != nil ? breakPlayer : focusPlayer
        (active ?? focusPlayer ?? player(for: .focus)).show()
    }

    // MARK: Private

    private func player(for phase: Phase) -> WebPlayer {
        if phase == .shortBreak {
            if let breakPlayer { return breakPlayer }
            let p = WebPlayer(title: "PomoTunes – Break Music")
            breakPlayer = p
            return p
        }
        if let focusPlayer { return focusPlayer }
        let p = WebPlayer(title: "PomoTunes – Music")
        focusPlayer = p
        return p
    }

    private func pushState() {
        let focusShouldPlay = playing && currentPhase == .focus
        let breakShouldPlay = playing && currentPhase == .shortBreak && breakPick != nil
        focusPlayer?.desiredPlaying = focusShouldPlay && focusPick != nil
        breakPlayer?.desiredPlaying = breakShouldPlay
        focusPlayer?.reconcile()
        breakPlayer?.reconcile()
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

    private func reconcileTick() {
        focusPlayer?.reconcile()
        breakPlayer?.reconcile()
        let active = (currentPhase == .shortBreak && breakPick != nil) ? breakPlayer : focusPlayer
        nowPlaying = active?.nowPlaying ?? ""
        status = active?.lastStatus ?? ""
    }
}
