import PomoCore
import SwiftUI

struct RootView: View {
    @Environment(PhoneModel.self) private var model

    var body: some View {
        NavigationStack {
            Group {
                switch model.engine.state.phase {
                case .idle: SetupScreen()
                case .focus, .shortBreak, .finished: SessionScreen()
                }
            }
            .navigationTitle("PomoTunes")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
