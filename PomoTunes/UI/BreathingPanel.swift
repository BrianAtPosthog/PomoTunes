import AppKit
import PomoCore
import SwiftUI

/// A small floating window that appears when a break starts (if breathing is on) and closes
/// itself when the exercise ends. The popover shows the same guide; this one is for when the
/// popover is closed, which is most of the time.
@MainActor
final class BreathingPanel {
    private var panel: NSPanel?
    private var closeTimer: Timer?

    func show(window: BreathingWindow, engine: PomodoroEngine) {
        close()
        let accent = Theme.accent(for: engine.state.phase)
        let view = VStack(spacing: 8) {
            Text("Take a breath").font(.headline)
            BreathingView(window: window, accent: accent) { [weak self] in self?.close() }
        }
        .padding(16)
        .frame(width: 280)
        .background(Theme.background)
        let hosting = NSHostingController(rootView: view)
        let p = NSPanel(contentViewController: hosting)
        p.styleMask = [.titled, .closable, .nonactivatingPanel, .fullSizeContentView]
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.isFloatingPanel = true
        p.level = .floating
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.setContentSize(hosting.view.fittingSize)
        if let screen = NSScreen.main {
            let f = screen.visibleFrame
            p.setFrameOrigin(NSPoint(x: f.maxX - p.frame.width - 24, y: f.maxY - p.frame.height - 24))
        }
        p.orderFrontRegardless()
        panel = p
        let t = Timer(timeInterval: window.end.timeIntervalSinceNow + 0.5, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        RunLoop.main.add(t, forMode: .common)
        closeTimer = t
    }

    func close() {
        closeTimer?.invalidate()
        closeTimer = nil
        panel?.orderOut(nil)
        panel = nil
    }
}
