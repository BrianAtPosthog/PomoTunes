import SwiftUI

@main
struct PomoTunesWatchApp: App {
    @State private var model = WatchModel()

    var body: some Scene {
        WindowGroup {
            WatchSessionView()
                .environment(model)
        }
    }
}
