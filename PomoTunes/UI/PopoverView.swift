import PomoCore
import SwiftUI

/// Root of the menu bar popover: setup when idle, the running session otherwise.
struct PopoverView: View {
    @Environment(AppModel.self) private var model
    private var engine: PomodoroEngine { model.engine }
    @State private var showIntro = !Onboarding.seen

    var body: some View {
        Group {
            if showIntro, engine.state.phase == .idle {
                OnboardingView(compact: true) {
                    Onboarding.seen = true
                    showIntro = false
                    model.startDemo()
                } onDone: {
                    Onboarding.seen = true
                    showIntro = false
                }
            } else {
                switch engine.state.phase {
                case .idle: SetupView(onShowIntro: { showIntro = true })
                case .focus, .shortBreak, .longBreak, .finished: SessionView()
                }
            }
        }
        .frame(width: 320)
    }
}

/// Shared bottom row: open the player window and quit.
struct FooterBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack {
            Menu {
                Button("YouTube Music") { model.music.showPlayer(for: .youtubeMusic) }
                Button("Spotify") { model.music.showPlayer(for: .spotify) }
            } label: {
                Label("Open Player", systemImage: "music.note.tv")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            Button {
                model.showMainWindow()
            } label: { Label("Tasks", systemImage: "checklist") }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Open the PomoTunes window with your tasks and stats")
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
        }
        .font(.callout)
    }
}
