import PomoCore
import SwiftUI

struct RootView: View {
    @Environment(PhoneModel.self) private var model
    @State private var showIntro = !Onboarding.seen

    var body: some View {
        NavigationStack {
            Group {
                switch model.engine.state.phase {
                case .idle: SetupScreen(onShowIntro: { showIntro = true })
                case .focus, .shortBreak, .longBreak, .finished: SessionScreen()
                }
            }
            .navigationTitle("PomoTunes")
            .navigationBarTitleDisplayMode(.inline)
        }
        .fullScreenCover(isPresented: $showIntro) {
            OnboardingView {
                Onboarding.seen = true
                showIntro = false
                model.startDemo()
            } onDone: {
                Onboarding.seen = true
                showIntro = false
            }
            .background(Theme.background)
        }
    }
}
