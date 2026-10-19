import PomoCore
import SwiftUI

/// Root of the menu bar popover: setup when idle, the running session otherwise.
struct PopoverView: View {
    @Environment(AppModel.self) private var model
    private var engine: PomodoroEngine { model.engine }

    var body: some View {
        Group {
            switch engine.state.phase {
            case .idle: SetupView()
            case .focus, .shortBreak, .longBreak, .finished: SessionView()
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
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
        }
        .font(.callout)
    }
}
