import ActivityKit
import Foundation
import Observation
import PomoCore
import UIKit
import UserNotifications
import WidgetKit

/// Wires the shared engine to the phone: music, local notifications, and widget reloads.
/// Music on the phone: built-in ambient sounds play in the app; YouTube Music and Spotify
/// are opened in their own apps (Spotify's phone SDK comes in a later step).
@MainActor @Observable
final class PhoneModel {
    let engine = PomodoroEngine()
    let library = MusicLibrary()
    private let ambient = AmbientPlayer()
    private let libraryPlayer = LibraryPlayer()
    /// Whichever of the in-app players is carrying the current pick.
    private var localPlayer: (any MusicPlayer)?
    @ObservationIgnored private let watch = WatchBridge()
    @ObservationIgnored private var activity: Activity<SessionActivityAttributes>?
    private(set) var nowPlaying = "" {
        didSet { watch.send(SessionSnapshot(state: engine.state, nowPlaying: nowPlaying, breathing: engine.config.breathing, breathingSeconds: engine.config.breathingSeconds, countdownDings: engine.config.countdownDings)) }
    }

    private var focusPick: MusicPick?
    private var breakPick: MusicPick?

    init() {
        engine.onEnterPhase = { [unowned self] phase in apply(phase: phase, playing: true) }
        engine.onPlaybackChange = { [unowned self] playing in apply(phase: engine.state.phase, playing: playing) }
        engine.onNotify = { _, _ in }   // phase-change alerts are scheduled ahead, see schedule()
        LiveActivityCommands.shared.handler = { [unowned self] command in
            NSLog("[live] command %@ phase=%@ running=%d", "\(command)", engine.state.phase.rawValue, engine.state.isRunning ? 1 : 0)
            switch command {
            case .togglePause: engine.togglePause()
            case .skip: engine.skip()
            }
        }
        engine.onPublish = { [unowned self] state in
            WidgetCenter.shared.reloadAllTimelines()
            scheduleNotifications()
            updateLiveActivity(state)
            watch.send(SessionSnapshot(state: state, nowPlaying: nowPlaying, breathing: engine.config.breathing, breathingSeconds: engine.config.breathingSeconds, countdownDings: engine.config.countdownDings))
        }
        engine.onCountdownTick = { [unowned self] left in
            if engine.config.fadeMusicAtEnd { localPlayer?.setVolumeScale(AppModelFade.scale(secondsLeft: left)) }
            guard engine.config.countdownDings else { return }
            Chime.shared.countdown(secondsLeft: left)
            if left <= 1 {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } else {
                UIImpactFeedbackGenerator(style: left <= 3 ? .heavy : .light).impactOccurred()
            }
        }
        watch.onCommand = { [unowned self] command in
            switch command {
            case .pause: engine.pause()
            case .resume: engine.resume()
            case .skip: engine.skip()
            case .reset: engine.reset()
            case .skipTrack: skipTrack()
            }
        }
        engine.onStop = { [unowned self] in
            for p in [ambient, libraryPlayer] as [any MusicPlayer] { p.desiredPlaying = false; p.reconcile() }
            nowPlaying = ""
        }
    }

    // MARK: Live Activity (lock screen + Dynamic Island)

    private func updateLiveActivity(_ state: TimerState) {
        NSLog("[live] update phase=%@ running=%d hasActivity=%d", state.phase.rawValue, state.isRunning ? 1 : 0, activity == nil ? 0 : 1)
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let content = ActivityContent(state: SessionActivityAttributes.ContentState(state: state, nowPlaying: nowPlaying), staleDate: nil)
        if state.isActive {
            if let activity {
                Task { await activity.update(content) }
            } else {
                activity = try? Activity.request(attributes: SessionActivityAttributes(startedAt: Date()), content: content, pushType: nil)
            }
        } else if let current = activity {
            activity = nil
            let policy: ActivityUIDismissalPolicy = state.phase == .finished ? .after(Date().addingTimeInterval(60)) : .immediate
            Task { await current.end(content, dismissalPolicy: policy) }
        }
    }

    /// Keeps the now-playing title fresh as library tracks advance.
    func refreshNowPlaying() {
        if let localPlayer, !localPlayer.nowPlaying.isEmpty { nowPlaying = localPlayer.nowPlaying }
    }

    /// The onboarding demo: two short focus blocks with the built-in lo-fi around a 20-second break.
    func startDemo() {
        focusPick = LibraryGenre.lofi.pick
        breakPick = nil
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        engine.startDemo()
    }

    func startSession() {
        focusPick = library.pick(id: engine.config.focusPickID)
        breakPick = library.pick(id: engine.config.breakPickID)
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        engine.start()
    }

    func skipTrack() {
        localPlayer?.skipTrack()
        nowPlaying = localPlayer?.nowPlaying ?? nowPlaying
    }

    /// Developer hook: `POMOTUNES_AUTOSTART="focusSec,breakSec,count[,pickURL]"` starts a session
    /// on launch (pass it to `simctl launch` as SIMCTL_CHILD_POMOTUNES_AUTOSTART). No-op otherwise.
    func debugAutostartIfRequested() {
        guard let spec = ProcessInfo.processInfo.environment["POMOTUNES_AUTOSTART"], engine.state.phase == .idle else { return }
        let parts = spec.split(separator: ",", maxSplits: 3).map(String.init)
        guard parts.count >= 3, let f = Int(parts[0]), let b = Int(parts[1]), let n = Int(parts[2]) else { return }
        engine.debugDurations = (f, b)
        engine.config.pomodoroCount = n
        let env = ProcessInfo.processInfo.environment
        if let style = BreathingStyle(rawValue: env["POMOTUNES_BREATHING"] ?? "") {
            engine.config.breathing = style
            engine.config.breathingSeconds = Int(env["POMOTUNES_BREATHING_SECONDS"] ?? "") ?? 40
        }
        engine.config.focusPickID = parts.count >= 4 ? library.add(parts[3])?.id : nil
        startSession()
    }

    private func apply(phase: Phase, playing: Bool) {
        let pick: MusicPick? = phase == .focus ? focusPick : (phase.isBreak ? breakPick : nil)
        guard let pick, playing else {
            for p in [ambient, libraryPlayer] as [any MusicPlayer] { p.desiredPlaying = false; p.reconcile() }
            if phase.isBreak, breakPick == nil { nowPlaying = "" }
            return
        }
        for p in [ambient, libraryPlayer] as [any MusicPlayer] { p.setVolumeScale(1) }
        switch pick.provider {
        case .ambient, .library:
            let active: any MusicPlayer = pick.provider == .ambient ? ambient : libraryPlayer
            let other: any MusicPlayer = pick.provider == .ambient ? libraryPlayer : ambient
            other.desiredPlaying = false
            other.reconcile()
            active.load(pick)
            active.desiredPlaying = true
            active.reconcile()
            localPlayer = active
            nowPlaying = active.nowPlaying
        case .youtubeMusic, .spotify:
            for p in [ambient, libraryPlayer] as [any MusicPlayer] { p.desiredPlaying = false; p.reconcile() }
            localPlayer = nil
            nowPlaying = pick.title
            // No background control on phones: hand the link to the service's own app.
            UIApplication.shared.open(pick.url)
        }
    }

    /// One local notification per upcoming phase change, so they fire even when suspended.
    private func scheduleNotifications() {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        for item in engine.upcomingPhaseEnds() {
            let content = UNMutableNotificationContent()
            let isLast = item.phase == .focus && item.pomodoro >= engine.state.totalPomodoros
            if isLast {
                content.title = "Session complete"
                content.body = "All \(engine.state.totalPomodoros) pomodoros done. Nice work."
            } else if item.phase == .focus {
                content.title = "Break time"
                content.body = "Pomodoro \(item.pomodoro) of \(engine.state.totalPomodoros) done."
            } else {
                content.title = "Focus"
                content.body = "Pomodoro \(item.pomodoro + 1) of \(engine.state.totalPomodoros)."
            }
            content.sound = .default
            let seconds = max(1, item.date.timeIntervalSinceNow)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
            center.add(UNNotificationRequest(identifier: "phase-\(item.date.timeIntervalSince1970)", content: content, trigger: trigger))

            // Heads-up 10 seconds before the end, for when the app is in the background.
            // (In the foreground the per-second dings and haptics cover this.)
            if engine.config.countdownDings, seconds > 12 {
                let warn = UNMutableNotificationContent()
                warn.title = "10 seconds left"
                warn.body = item.phase == .focus ? "Wrap up: break coming." : "Break's almost over."
                warn.sound = .default
                let warnTrigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds - 10, repeats: false)
                center.add(UNNotificationRequest(identifier: "warn-\(item.date.timeIntervalSince1970)", content: warn, trigger: warnTrigger))
            }
        }
    }
}

enum AppModelFade {
    /// 10 s left → 1.0 … 1 s left → 0.05: an ease-out so the drop is gentle at first.
    static func scale(secondsLeft: Int) -> Float {
        let t = Float(max(0, min(10, secondsLeft))) / 10
        return max(0.05, t * t)
    }
}
