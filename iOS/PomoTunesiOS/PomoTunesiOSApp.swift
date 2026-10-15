import PomoCore
import SwiftUI

@main
struct PomoTunesiOSApp: App {
    @State private var model = PhoneModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(Theme.accent(for: .focus))
                .onAppear { model.debugAutostartIfRequested() }
        }
        .onChange(of: scenePhase) { _, phase in
            // The engine's ticks stop while suspended; catch up when we come back.
            if phase == .active { model.engine.catchUp() }
        }
    }
}
