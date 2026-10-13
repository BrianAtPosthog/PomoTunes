import AppKit
import Foundation
import Observation
import WidgetKit

/// Drives the session: phases, countdown, music, notifications, and the shared state the widget reads.
@MainActor @Observable
final class PomodoroEngine {
    /// One engine for the whole app: the menu bar label, the popover, and the app delegate all use it.
    static let shared = PomodoroEngine()

    var config = SessionConfig.load()
    private(set) var state = TimerState()
    /// Updated once a second while a session is active, so views recompute the countdown.
    private(set) var now = Date()

    let library = MusicLibrary()
    let music = MusicController()

    /// Debug override (seconds) so a whole session can be exercised in under a minute.
    var debugDurations: (focus: Int, breakTime: Int)?

    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored var onPhaseChange: ((TimerState) -> Void)?

    var remainingSeconds: Int { state.remaining(at: now) }
    var isActive: Bool { state.isActive }
    var phaseProgress: Double {
        guard state.phaseDuration > 0 else { return 0 }
        return min(1, max(0, 1 - Double(remainingSeconds) / Double(state.phaseDuration)))
    }

    private var focusSeconds: Int { debugDurations?.focus ?? config.focusMinutes * 60 }
    private var breakSeconds: Int { debugDurations?.breakTime ?? config.breakMinutes * 60 }

    // MARK: Controls

    func start() {
        config.save()
        Notifier.shared.requestAuthorizationIfNeeded()
        music.prepare(focus: library.pick(id: config.focusPickID),
                      breakPick: library.pick(id: config.breakPickID),
                      loopSingleTrack: config.loopSingleTrack)
        now = Date()
        state = TimerState(phase: .idle, currentPomodoro: 1, totalPomodoros: config.pomodoroCount)
        enter(.focus, duration: focusSeconds)
        startTicking()
        log("session started: \(config.pomodoroCount) × \(focusSeconds)s focus / \(breakSeconds)s break")
    }

    func pause() {
        guard state.isActive, state.isRunning else { return }
        now = Date()
        state.remainingSeconds = state.remaining(at: now)
        state.isRunning = false
        state.phaseEnd = nil
        music.setPlaying(false)
        publish()
        log("paused with \(state.remainingSeconds)s left")
    }

    func resume() {
        guard state.isActive, !state.isRunning else { return }
        now = Date()
        state.phaseEnd = now.addingTimeInterval(Double(state.remainingSeconds))
        state.isRunning = true
        music.setPlaying(true)
        publish()
        log("resumed")
    }

    func togglePause() { state.isRunning ? pause() : resume() }

    func skip() {
        guard state.isActive else { return }
        log("skipped \(state.phase.rawValue)")
        advance()
    }

    /// Stops everything and returns to the setup screen.
    func reset() {
        stopTicking()
        state = TimerState()
        music.stop()
        publish()
        log("reset")
    }

    // MARK: Phase machine

    private func tick() {
        now = Date()
        if state.isRunning, let end = state.phaseEnd, now >= end {
            advance()
        }
    }

    private func advance() {
        now = Date()
        switch state.phase {
        case .focus:
            if state.currentPomodoro >= state.totalPomodoros {
                finish()
            } else {
                enter(.shortBreak, duration: breakSeconds)
                Notifier.shared.notify(title: "Break time", body: "Pomodoro \(state.currentPomodoro) of \(state.totalPomodoros) done. \(config.breakMinutes) minute break.")
            }
        case .shortBreak:
            state.currentPomodoro += 1
            enter(.focus, duration: focusSeconds)
            Notifier.shared.notify(title: "Focus", body: "Pomodoro \(state.currentPomodoro) of \(state.totalPomodoros). \(config.focusMinutes) minutes.")
        case .idle, .finished:
            break
        }
    }

    private func enter(_ phase: Phase, duration: Int) {
        state.phase = phase
        state.phaseDuration = duration
        state.remainingSeconds = duration
        state.phaseEnd = now.addingTimeInterval(Double(duration))
        state.isRunning = true
        music.apply(phase: phase)
        publish()
        log("→ \(phase.rawValue) (\(duration)s), pomodoro \(state.currentPomodoro)/\(state.totalPomodoros)")
    }

    private func finish() {
        stopTicking()
        state.phase = .finished
        state.isRunning = false
        state.phaseEnd = nil
        state.remainingSeconds = 0
        music.stop()
        Notifier.shared.notify(title: "Session complete", body: "All \(state.totalPomodoros) pomodoros done. Nice work.")
        publish()
        log("finished")
    }

    private func publish() {
        state.updatedAt = now
        state.save()
        WidgetCenter.shared.reloadAllTimelines()
        onPhaseChange?(state)
    }

    private func startTicking() {
        stopTicking()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    private func stopTicking() {
        ticker?.invalidate()
        ticker = nil
    }

    private func log(_ message: String) {
        #if DEBUG
        print("[engine] \(message)")
        #else
        if ProcessInfo.processInfo.environment["POMOTUNES_LOG"] != nil { print("[engine] \(message)") }
        #endif
    }
}
