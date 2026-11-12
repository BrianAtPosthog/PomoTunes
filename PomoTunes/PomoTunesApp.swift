import PomoCore
import SwiftUI

@main
struct PomoTunesApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let model = AppModel.shared

    var body: some Scene {
        MenuBarExtra {
            PopoverView()
                .environment(model)
        } label: {
            MenuBarLabel(engine: model.engine)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // A brand-new launch means no session is running; make sure the widget agrees.
        TimerState().save()
        if SessionConfig.load().showDockIcon { NSApp.setActivationPolicy(.regular) }
        // The window is the app; open it unless a debug run says otherwise.
        if ProcessInfo.processInfo.environment["POMOTUNES_AUTOSTART"] == nil { AppModel.shared.showMainWindow() }
        DebugHooks.runIfRequested()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        AppModel.shared.showMainWindow()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        TimerState().save()
    }
}
