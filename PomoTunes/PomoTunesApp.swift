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
        DebugHooks.runIfRequested()
    }

    func applicationWillTerminate(_ notification: Notification) {
        TimerState().save()
    }
}
