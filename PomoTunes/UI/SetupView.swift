import PomoCore
import SwiftUI

/// Pick durations, how many pomodoros, and the music, then start.
struct SetupView: View {
    @Environment(AppModel.self) private var model
    @State private var linkText = ""
    @State private var linkError: String?
    @State private var showSaved = false

    var body: some View {
        @Bindable var engine = model.engine
        VStack(alignment: .leading, spacing: 14) {
            header

            GroupBox("Session") {
                VStack(spacing: 8) {
                    stepperRow("Focus", value: $engine.config.focusMinutes, range: SessionConfig.focusRange, unit: "min")
                    stepperRow("Break", value: $engine.config.breakMinutes, range: SessionConfig.breakRange, unit: "min")
                    stepperRow("Pomodoros", value: $engine.config.pomodoroCount, range: SessionConfig.countRange, unit: "")
                    HStack {
                        Text("Total").foregroundStyle(.secondary)
                        Spacer()
                        Text(totalDescription).foregroundStyle(.secondary)
                    }
                    .font(.caption)
                }
                .padding(.top, 4)
            }

            GroupBox("Music") {
                VStack(alignment: .leading, spacing: 8) {
                    Picker("Focus", selection: $engine.config.focusPickID) {
                        Text("None").tag(UUID?.none)
                        ForEach(model.library.allPicks) { pick in
                            Text(pick.title).tag(Optional(pick.id))
                        }
                    }
                    Picker("Break", selection: $engine.config.breakPickID) {
                        Text("Pause the music").tag(UUID?.none)
                        ForEach(model.library.allPicks) { pick in
                            Text(pick.title).tag(Optional(pick.id))
                        }
                    }
                    Toggle("Loop single songs", isOn: $engine.config.loopSingleTrack)
                        .toggleStyle(.checkbox)
                        .font(.callout)

                    Divider()

                    HStack(spacing: 6) {
                        TextField("Paste a YouTube Music, YouTube, or Spotify link", text: $linkText)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit(addLink)
                        Button("Add", action: addLink)
                            .disabled(linkText.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    if let linkError {
                        Text(linkError).font(.caption).foregroundStyle(.red)
                    }
                    if !model.library.picks.isEmpty {
                        DisclosureGroup(isExpanded: $showSaved) {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(model.library.picks) { pick in
                                    HStack {
                                        Image(systemName: pick.provider == .spotify ? "waveform" : "play.rectangle")
                                            .foregroundStyle(.secondary)
                                        Text(pick.title).lineLimit(1)
                                        Spacer()
                                        Button {
                                            model.library.remove(id: pick.id)
                                            if model.engine.config.focusPickID == pick.id { model.engine.config.focusPickID = nil }
                                            if model.engine.config.breakPickID == pick.id { model.engine.config.breakPickID = nil }
                                        } label: { Image(systemName: "trash") }
                                        .buttonStyle(.plain)
                                        .foregroundStyle(.secondary)
                                    }
                                    .font(.callout)
                                }
                            }
                            .padding(.top, 4)
                        } label: {
                            Text("Saved links (\(model.library.picks.count))").font(.callout)
                        }
                    }
                }
                .padding(.top, 4)
            }

            Button {
                model.startSession()
            } label: {
                Label("Start Session", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)

            Text("Sign in to YouTube Music or Spotify once in the player window and the app stays signed in.")
                .font(.caption2)
                .foregroundStyle(.secondary)

            FooterBar()
        }
        .padding(14)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "timer").font(.title2).foregroundStyle(.orange)
            Text("PomoTunes").font(.title3.weight(.semibold))
            Spacer()
        }
    }

    private var totalDescription: String {
        let minutes = model.engine.config.totalMinutes
        return minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min"
    }

    private func stepperRow(_ title: String, value: Binding<Int>, range: ClosedRange<Int>, unit: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(unit.isEmpty ? "\(value.wrappedValue)" : "\(value.wrappedValue) \(unit)")
                .monospacedDigit()
                .frame(minWidth: 52, alignment: .trailing)
            Stepper("", value: value, in: range).labelsHidden()
        }
    }

    private func addLink() {
        let text = linkText
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        if let pick = model.library.add(text) {
            if model.engine.config.focusPickID == nil { model.engine.config.focusPickID = pick.id }
            linkText = ""
            linkError = nil
            showSaved = true
        } else {
            linkError = "That doesn't look like a YouTube Music, YouTube, or Spotify link."
        }
    }
}
