import Foundation
import Observation

/// The session state machine: focus → break → focus … → finished, with pause, skip, and reset.
/// Platform-neutral. Hosts (the Mac app, the iPhone app, …) hook the closures to drive music,
/// post notifications, and reload widgets. The engine itself only keeps time and saves state.
@MainActor @Observable
public final class PomodoroEngine {
    public var config: SessionConfig
    public private(set) var state = TimerState()
    /// Updated once a second while a session is active, so views recompute the countdown.
    public private(set) var now = Date()

    /// Debug override (seconds) so a whole session can be exercised in under a minute.
    public var debugDurations: (focus: Int, breakTime: Int)?

    // Host hooks. All called on the main actor.
    @ObservationIgnored public var onEnterPhase: ((Phase) -> Void)?
    @ObservationIgnored public var onPlaybackChange: ((Bool) -> Void)?
    @ObservationIgnored public var onNotify: ((_ title: String, _ body: String) -> Void)?
    @ObservationIgnored public var onPublish: ((TimerState) -> Void)?
    @ObservationIgnored public var onStop: (() -> Void)?
    /// Fired once per second while a running phase has 10...1 seconds left.
    @ObservationIgnored public var onCountdownTick: ((_ secondsLeft: Int) -> Void)?
    /// A focus block ran to its natural end (not skipped). Hosts log it against the task.
    @ObservationIgnored public var onFocusCompleted: ((_ startedAt: Date, _ endedAt: Date, _ taskID: Int64?) -> Void)?
    @ObservationIgnored private var focusStartedAt: Date?
    @ObservationIgnored private var lastCountdownKey: String?

    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private let stateDefaults: UserDefaults
    @ObservationIgnored private let configDefaults: UserDefaults

    public init(defaults: UserDefaults = AppGroup.defaults, configDefaults: UserDefaults = .standard) {
        self.stateDefaults = defaults
        self.configDefaults = configDefaults
        self.config = SessionConfig.load(from: configDefaults)
    }

    public var remainingSeconds: Int { state.remaining(at: now) }
    public var isActive: Bool { state.isActive }
    public var phaseProgress: Double { state.progress(at: now) }

    private var focusSeconds: Int { debugDurations?.focus ?? config.focusSeconds }
    private var breakSeconds: Int { debugDurations?.breakTime ?? config.breakSeconds }
    private var longBreakSeconds: Int { debugDurations.map { $0.breakTime * 3 } ?? config.longBreakSeconds }

    private func breakPhase(afterPomodoro n: Int) -> (Phase, Int) {
        config.isLongBreak(afterPomodoro: n) ? (.longBreak, longBreakSeconds) : (.shortBreak, breakSeconds)
    }

    // MARK: Controls

    public func start(taskID: Int64? = nil, taskTitle: String? = nil) {
        config.save(to: configDefaults)
        now = Date()
        state = TimerState(phase: .idle, currentPomodoro: 1, totalPomodoros: config.pomodoroCount, taskID: taskID, taskTitle: taskTitle)
        enter(.focus, duration: focusSeconds)
        startTicking()
        log("session started: \(config.pomodoroCount) × \(focusSeconds)s focus / \(breakSeconds)s break")
    }

    /// Two 45-second focus blocks around a 20-second break (under two minutes) so new users see
    /// the whole flow: dings, the break, breathing if on, and the finish. Leaves saved settings alone.
    public func startDemo() {
        debugDurations = (focus: 45, breakTime: 20)
        let saved = config
        config.pomodoroCount = 2
        config.longBreakEvery = 0
        start()
        config = saved
    }

    public func pause() {
        guard state.isActive, state.isRunning else { return }
        now = Date()
        state.remainingSeconds = state.remaining(at: now)
        state.isRunning = false
        state.phaseEnd = nil
        onPlaybackChange?(false)
        publish()
        log("paused with \(state.remainingSeconds)s left")
    }

    public func resume() {
        guard state.isActive, !state.isRunning else { return }
        now = Date()
        state.phaseEnd = now.addingTimeInterval(Double(state.remainingSeconds))
        state.isRunning = true
        onPlaybackChange?(true)
        publish()
        log("resumed")
    }

    public func togglePause() { state.isRunning ? pause() : resume() }

    /// Changes (or clears) the task mid-session; the next completed focus block is logged to it.
    public func setTask(id: Int64?, title: String?) {
        state.taskID = id
        state.taskTitle = title
        publish()
    }

    public func skip() {
        guard state.isActive else { return }
        log("skipped \(state.phase.rawValue)")
        now = Date()
        focusStartedAt = nil   // a skipped focus block doesn't count
        advance()
    }

    /// Stops everything and returns to the setup screen.
    public func reset() {
        stopTicking()
        focusStartedAt = nil
        if debugDurations?.focus == 45, debugDurations?.breakTime == 20 { debugDurations = nil }   // demo over
        state = TimerState()
        onStop?()
        publish()
        log("reset")
    }

    // MARK: Phase machine

    private func tick() {
        catchUp()
        guard state.isRunning, let end = state.phaseEnd else { return }
        let left = state.remaining(at: now)
        guard (1...10).contains(left) else { return }
        let key = "\(end.timeIntervalSince1970)-\(left)"
        guard key != lastCountdownKey else { return }
        lastCountdownKey = key
        onCountdownTick?(left)
    }

    /// Advances through every phase whose end has already passed. Called every second while
    /// running, and by hosts when they come back to the foreground after being suspended
    /// (phones), so a session keeps correct time even if no ticks were delivered for a while.
    public func catchUp() {
        let wallClock = Date()
        var guardCount = 0
        while state.isRunning, let end = state.phaseEnd, wallClock >= end, guardCount < 64 {
            now = end          // the next phase starts exactly when this one ended
            advance()
            guardCount += 1
        }
        now = wallClock
    }

    /// Ends of the upcoming phases, for hosts that schedule local notifications ahead of time.
    /// Starts from the current phase and projects forward through the rest of the session.
    public func upcomingPhaseEnds() -> [(date: Date, phase: Phase, pomodoro: Int)] {
        guard state.isRunning, var end = state.phaseEnd else { return [] }
        var result: [(Date, Phase, Int)] = []
        var phase = state.phase
        var pomodoro = state.currentPomodoro
        while phase == .focus || phase.isBreak {
            result.append((end, phase, pomodoro))
            if phase == .focus {
                if pomodoro >= state.totalPomodoros { break }
                let (next, seconds) = breakPhase(afterPomodoro: pomodoro)
                phase = next
                end = end.addingTimeInterval(Double(seconds))
            } else {
                phase = .focus
                pomodoro += 1
                end = end.addingTimeInterval(Double(focusSeconds))
            }
        }
        return result
    }

    /// Moves to the next phase, starting it at `now` (callers set `now` first).
    private func advance() {
        switch state.phase {
        case .focus:
            if let startedAt = focusStartedAt {
                focusStartedAt = nil
                onFocusCompleted?(startedAt, now, state.taskID)
            }
            if state.currentPomodoro >= state.totalPomodoros {
                finish()
            } else {
                let (phase, seconds) = breakPhase(afterPomodoro: state.currentPomodoro)
                enter(phase, duration: seconds)
                onNotify?(phase == .longBreak ? "Long break" : "Break time",
                          "Pomodoro \(state.currentPomodoro) of \(state.totalPomodoros) done. \(seconds / 60) minute break.")
            }
        case .shortBreak, .longBreak:
            state.currentPomodoro += 1
            enter(.focus, duration: focusSeconds)
            onNotify?("Focus", "Pomodoro \(state.currentPomodoro) of \(state.totalPomodoros). \(config.focusMinutes) minutes.")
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
        if phase == .focus { focusStartedAt = now }
        onEnterPhase?(phase)
        publish()
        log("→ \(phase.rawValue) (\(duration)s), pomodoro \(state.currentPomodoro)/\(state.totalPomodoros)")
    }

    private func finish() {
        stopTicking()
        state.phase = .finished
        state.isRunning = false
        state.phaseEnd = nil
        state.remainingSeconds = 0
        onStop?()
        onNotify?("Session complete", "All \(state.totalPomodoros) pomodoros done. Nice work.")
        publish()
        log("finished")
    }

    /// Moves the current phase's end into the past, as if time had passed while suspended.
    public func rewindForTesting(seconds: TimeInterval) {
        state.phaseEnd = state.phaseEnd?.addingTimeInterval(-seconds)
        focusStartedAt = focusStartedAt?.addingTimeInterval(-seconds)
    }

    /// Runs one timer tick immediately.
    public func tickForTesting() { tick() }

    private func publish() {
        state.updatedAt = now
        state.save(to: stateDefaults)
        onPublish?(state)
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
        if ProcessInfo.processInfo.environment["POMOTUNES_LOG"] != nil { print("[engine] \(message)") }
    }
}
