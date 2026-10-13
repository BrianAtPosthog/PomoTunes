import SwiftUI

@main
struct PomoTunesApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let engine = PomodoroEngine.shared

    var body: some Scene {
        MenuBarExtra {
            PopoverView()
                .environment(engine)
        } label: {
            MenuBarLabel(engine: engine)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // A brand-new launch means no session is running; make sure the widget agrees.
        TimerState().save()
        DebugHooks.runIfRequested()
    }

    func applicationWillTerminate(_ notification: Notification) {
        TimerState().save()
    }
}
