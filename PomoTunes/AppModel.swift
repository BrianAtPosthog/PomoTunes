import AppKit
import Foundation
import Observation
import PomoCore
import WidgetKit

/// Wires the platform-neutral engine to the Mac-specific pieces: music players, notifications,
/// and widget reloads. Views talk to this.
@MainActor @Observable
final class AppModel {
    static let shared = AppModel()

    let engine = PomodoroEngine()
    let library = MusicLibrary()
    let music = MusicController()
    private let breathingPanel = BreathingPanel()

    init() {
        engine.onEnterPhase = { [unowned self] phase in
            music.apply(phase: phase)
            if let window = BreathingWindow.current(state: engine.state, style: engine.config.breathing, seconds: engine.config.breathingSeconds, now: engine.now) {
                breathingPanel.show(window: window, engine: engine)
            } else {
                breathingPanel.close()
            }
        }
        engine.onPlaybackChange = { [unowned self] playing in music.setPlaying(playing) }
        engine.onNotify = { title, body in Notifier.shared.notify(title: title, body: body) }
        engine.onPublish = { _ in WidgetCenter.shared.reloadAllTimelines() }
        engine.onStop = { [unowned self] in music.stop(); breathingPanel.close() }
        engine.onCountdownTick = { [unowned self] left in
            if engine.config.fadeMusicAtEnd { music.setVolumeScale(Self.fadeScale(secondsLeft: left)) }
            if engine.config.countdownDings { Chime.shared.countdown(secondsLeft: left) }
            if ProcessInfo.processInfo.environment["POMOTUNES_LOG"] != nil { print("[chime] \(left)") }
        }
    }

    func startSession() {
        Notifier.shared.requestAuthorizationIfNeeded()
        music.prepare(focus: library.pick(id: engine.config.focusPickID),
                      breakPick: library.pick(id: engine.config.breakPickID),
                      loopSingleTrack: engine.config.loopSingleTrack)
        engine.start()
    }

    func skipTrack() { music.skipTrack() }

    /// 10 s left → 1.0 … 1 s left → 0.05: an ease-out so the drop is gentle at first.
    static func fadeScale(secondsLeft: Int) -> Float {
        let t = Float(max(0, min(10, secondsLeft))) / 10
        return max(0.05, t * t)
    }

    /// The onboarding demo: two short focus blocks with the built-in lo-fi around a 20-second break.
    func startDemo() {
        Notifier.shared.requestAuthorizationIfNeeded()
        music.prepare(focus: LibraryGenre.lofi.pick, breakPick: nil, loopSingleTrack: true)
        engine.startDemo()
    }
}
