import PomoCore
import SwiftUI

struct SetupScreen: View {
    @Environment(PhoneModel.self) private var model
    var onShowIntro: (() -> Void)?
    @State private var linkText = ""
    @State private var linkError: String?

    private let presets: [(String, Int, Int, Int)] = [("25 / 5 × 4", 25, 5, 4), ("50 / 10 × 3", 50, 10, 3), ("15 / 3 × 6", 15, 3, 6)]

    var body: some View {
        @Bindable var engine = model.engine
        Form {
            Section("Session") {
                HStack {
                    ForEach(presets, id: \.0) { preset in
                        Button(preset.0) {
                            engine.config.focusMinutes = preset.1
                            engine.config.breakMinutes = preset.2
                            engine.config.pomodoroCount = preset.3
                        }
                        .buttonStyle(.bordered)
                        .tint(isPreset(preset) ? Theme.accent(for: .focus) : .secondary)
                        .font(.footnote)
                    }
                }
                .buttonStyle(.borderless)
                Stepper("Focus  \(engine.config.focusMinutes) min", value: $engine.config.focusMinutes, in: SessionConfig.focusRange)
                Stepper("Break  \(engine.config.breakMinutes) min", value: $engine.config.breakMinutes, in: SessionConfig.breakRange)
                Stepper("Pomodoros  \(engine.config.pomodoroCount)", value: $engine.config.pomodoroCount, in: SessionConfig.countRange)
                Stepper("Long break every  \(engine.config.longBreakEvery == 0 ? "Off" : "\(engine.config.longBreakEvery)")", value: $engine.config.longBreakEvery, in: SessionConfig.longBreakEveryRange)
                if engine.config.longBreakEvery > 0 {
                    Stepper("Long break  \(engine.config.longBreakMinutes) min", value: $engine.config.longBreakMinutes, in: SessionConfig.longBreakRange)
                }
                LabeledContent("Total") { Text(totalDescription) }
            }

            Section("Alerts") {
                Toggle("Countdown dings in the last 10 seconds", isOn: $engine.config.countdownDings)
                Toggle("Fade the music out at the end", isOn: $engine.config.fadeMusicAtEnd)
            }

            Section("Breaks") {
                Picker("Breathing", selection: $engine.config.breathing) {
                    Text("Off").tag(BreathingStyle?.none)
                    ForEach(BreathingStyle.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                }
                if engine.config.breathing != nil {
                    Picker("Duration", selection: $engine.config.breathingSeconds) {
                        ForEach(SessionConfig.breathingSecondsOptions, id: \.self) { Text("\($0) s").tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }

            Section {
                Picker("Focus", selection: $engine.config.focusPickID) {
                    Text("None").tag(UUID?.none)
                    ForEach(model.library.allPicks) { pick in Text(pick.title).tag(Optional(pick.id)) }
                }
                Picker("Break", selection: $engine.config.breakPickID) {
                    Text("Pause the music").tag(UUID?.none)
                    ForEach(model.library.allPicks) { pick in Text(pick.title).tag(Optional(pick.id)) }
                }
                HStack {
                    TextField("Paste a YouTube Music or Spotify link", text: $linkText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit(addLink)
                    Button("Add", action: addLink)
                        .disabled(linkText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if let linkError { Text(linkError).font(.footnote).foregroundStyle(.red) }
                ForEach(model.library.picks) { pick in
                    Text(pick.title).lineLimit(1)
                }
                .onDelete { offsets in
                    for i in offsets { model.library.remove(id: model.library.picks[i].id) }
                }
            } header: {
                Text("Music")
            } footer: {
                Text("Ambient sounds play inside PomoTunes. YouTube Music and Spotify links open in their own apps when a phase starts.")
            }

            Section("Built-in music") {
                ForEach(LibraryGenre.allCases, id: \.self) { genre in
                    LibraryGenreRow(genre: genre, store: LibraryStore.shared)
                }
                NavigationLink("Credits") { CreditsView() }
                if let onShowIntro { Button("How it works", action: onShowIntro) }
            }

            Section {
                Button {
                    model.startSession()
                } label: {
                    Label("Start Session", systemImage: "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
        }
    }

    private func isPreset(_ p: (String, Int, Int, Int)) -> Bool {
        let c = model.engine.config
        return c.focusMinutes == p.1 && c.breakMinutes == p.2 && c.pomodoroCount == p.3
    }

    private var totalDescription: String {
        let minutes = model.engine.config.totalMinutes
        return minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min"
    }

    private func addLink() {
        if let pick = model.library.add(linkText) {
            if model.engine.config.focusPickID == nil { model.engine.config.focusPickID = pick.id }
            linkText = ""
            linkError = nil
        } else {
            linkError = "That doesn't look like a YouTube Music, YouTube, or Spotify link."
        }
    }
}
