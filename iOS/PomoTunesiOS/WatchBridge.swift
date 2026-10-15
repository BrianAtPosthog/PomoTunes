import Foundation
import WatchConnectivity

/// iPhone side of the Watch link: pushes session snapshots, receives commands.
final class WatchBridge: NSObject, WCSessionDelegate {
    var onCommand: ((SyncCommand) -> Void)?

    override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ snapshot: SessionSnapshot) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        // applicationContext is "latest state wins" and is delivered even if the watch app is closed.
        try? WCSession.default.updateApplicationContext(snapshot.encoded())
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(snapshot.encoded(), replyHandler: nil)
        }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let raw = message["command"] as? String, let command = SyncCommand(rawValue: raw) else { return }
        DispatchQueue.main.async { self.onCommand?(command) }
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
}
