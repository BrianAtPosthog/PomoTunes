import Foundation
import Observation
import PomoCore
import WatchConnectivity
import WatchKit

/// Watch side of the link: mirrors the phone's session and sends commands back.
@MainActor @Observable
final class WatchModel: NSObject, WCSessionDelegate {
    private(set) var snapshot = SessionSnapshot(state: TimerState(), nowPlaying: "")
    private(set) var now = Date()
    private(set) var phoneReachable = false
    @ObservationIgnored private var ticker: Timer?

    override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    @ObservationIgnored private var lastCountdownKey: String?

    private func tick() {
        now = Date()
        guard snapshot.countdownDings, state.isRunning, let end = state.phaseEnd else { return }
        let left = state.remaining(at: now)
        guard (1...10).contains(left) else { return }
        let key = "\(end.timeIntervalSince1970)-\(left)"
        guard key != lastCountdownKey else { return }
        lastCountdownKey = key
        WKInterfaceDevice.current().play(left <= 1 ? .success : (left <= 3 ? .directionUp : .click))
    }

    var state: TimerState { snapshot.state }
    var remaining: Int { state.remaining(at: now) }
    var progress: Double { state.progress(at: now) }

    func send(_ command: SyncCommand) {
        guard WCSession.default.activationState == .activated else { return }
        WCSession.default.sendMessage(["command": command.rawValue], replyHandler: nil)
    }

    private func apply(_ dict: [String: Any]) {
        guard let s = SessionSnapshot.decode(dict) else { return }
        DispatchQueue.main.async { MainActor.assumeIsolated { self.snapshot = s } }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        DispatchQueue.main.async { MainActor.assumeIsolated { self.apply(applicationContext) } }
    }
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        DispatchQueue.main.async { MainActor.assumeIsolated { self.apply(message) } }
    }
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let ctx = session.receivedApplicationContext
        let reachable = session.isReachable
        DispatchQueue.main.async { MainActor.assumeIsolated { self.apply(ctx); self.phoneReachable = reachable } }
    }
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        DispatchQueue.main.async { MainActor.assumeIsolated { self.phoneReachable = reachable } }
    }
}
