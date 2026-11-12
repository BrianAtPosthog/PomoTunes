import PomoCore
import SwiftUI

/// Pick durations, how many pomodoros, and the music, then start.
struct SetupView: View {
    @Environment(AppModel.self) private var model
    var onShowIntro: (() -> Void)?
    @State private var linkText = ""
    @State private var linkError: String?
    @State private var showSaved = false
    @State private var showCredits = false

    private let presets: [(String, Int, Int, Int)] = [("25 / 5 × 4", 25, 5, 4), ("50 / 10 × 3", 50, 10, 3), ("15 / 3 × 6", 15, 3, 6)]

    var body: some View {
        @Bindable var engine = model.engine
        VStack(alignment: .leading, spacing: 14) {
            header

            section("Session") {
                HStack(spacing: 6) {
                    ForEach(presets, id: \.0) { preset in
                        Button(preset.0) {
                            engine.config.focusMinutes = preset.1
                            engine.config.breakMinutes = preset.2
                            engine.config.pomodoroCount = preset.3
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tint(isPreset(preset) ? Theme.accent(for: .focus) : nil)
                    }
                }
                stepperRow("Focus", value: $engine.config.focusMinutes, range: SessionConfig.focusRange, unit: "min")
                stepperRow("Break", value: $engine.config.breakMinutes, range: SessionConfig.breakRange, unit: "min")
                stepperRow("Pomodoros", value: $engine.config.pomodoroCount, range: SessionConfig.countRange, unit: "")
                stepperRow("Long break every", value: $engine.config.longBreakEvery, range: SessionConfig.longBreakEveryRange, unit: "", zeroLabel: "Off")
                if engine.config.longBreakEvery > 0 {
                    stepperRow("Long break", value: $engine.config.longBreakMinutes, range: SessionConfig.longBreakRange, unit: "min")
                }
                HStack {
                    Text("Total").foregroundStyle(.secondary)
                    Spacer()
                    Text(totalDescription).foregroundStyle(.secondary)
                }
                .font(.caption)
            }

            section("Alerts") {
                Toggle("Countdown dings in the last 10 seconds", isOn: $engine.config.countdownDings)
                    .toggleStyle(.checkbox)
                    .font(.callout)
                Toggle("Fade the music out at the end", isOn: $engine.config.fadeMusicAtEnd)
                    .toggleStyle(.checkbox)
                    .font(.callout)
                Toggle("Do Not Disturb during focus", isOn: $engine.config.dndDuringFocus)
                    .toggleStyle(.checkbox)
                    .font(.callout)
                if engine.config.dndDuringFocus {
                    HStack(spacing: 6) {
                        if model.focusMode.installed {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            Text("Focus shortcuts installed").font(.caption).foregroundStyle(.secondary)
                        } else {
                            Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
                            Text("Needs two Shortcuts").font(.caption).foregroundStyle(.secondary)
                            Button("Install…") { model.focusMode.install() }.font(.caption).buttonStyle(.link)
                        }
                        Button { model.focusMode.refresh() } label: { Image(systemName: "arrow.clockwise") }.buttonStyle(.plain).font(.caption)
                    }
                    if let err = model.focusMode.lastError { Text(err).font(.caption2).foregroundStyle(.red) }
                }
            }

            section("Breaks") {
                Picker("Breathing", selection: $engine.config.breathing) {
                    Text("Off").tag(BreathingStyle?.none)
                    ForEach(BreathingStyle.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                }
                if engine.config.breathing != nil {
                    Picker("For", selection: $engine.config.breathingSeconds) {
                        ForEach(SessionConfig.breathingSecondsOptions, id: \.self) { Text("\($0) s").tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }

            section("Music") {
                Picker("Focus", selection: $engine.config.focusPickID) {
                    Text("None").tag(UUID?.none)
                    ForEach(model.library.allPicks) { pick in
                        Label(pick.title, systemImage: symbol(for: pick)).tag(Optional(pick.id))
                    }
                }
                Picker("Break", selection: $engine.config.breakPickID) {
                    Text("Pause the music").tag(UUID?.none)
                    ForEach(model.library.allPicks) { pick in
                        Label(pick.title, systemImage: symbol(for: pick)).tag(Optional(pick.id))
                    }
                }
                Toggle("Loop single songs", isOn: $engine.config.loopSingleTrack)
                    .toggleStyle(.checkbox)
                    .font(.callout)

                Divider().padding(.vertical, 2)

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
                                    Image(systemName: symbol(for: pick)).foregroundStyle(.secondary)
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

            section("App") {
                Toggle("Show PomoTunes in the Dock", isOn: $engine.config.showDockIcon)
                    .toggleStyle(.checkbox)
                    .font(.callout)
                    .onChange(of: engine.config.showDockIcon) { _, on in
                        engine.config.save()
                        NSApp.setActivationPolicy(on ? .regular : .accessory)
                    }
                Button { model.showMainWindow() } label: { Label("Open the Tasks window", systemImage: "checklist") }
                    .buttonStyle(.link).font(.callout)
            }

            section("Built-in music") {
                ForEach(LibraryGenre.allCases, id: \.self) { genre in
                    LibraryGenreRow(genre: genre, store: LibraryStore.shared)
                }
                HStack(spacing: 12) {
                    Button("Credits") { showCredits = true }
                    if let onShowIntro { Button("How it works", action: onShowIntro) }
                }
                .buttonStyle(.link).font(.caption)
            }

            Button {
                model.startSession()
            } label: {
                Label("Start Session", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent(for: .focus))
            .keyboardShortcut(.defaultAction)

            Text("Sign in to YouTube Music once in the player window and the app stays signed in. Spotify plays through the Spotify app.")
                .font(.caption2)
                .foregroundStyle(.secondary)

            FooterBar()
        }
        .padding(16)
        .sheet(isPresented: $showCredits) {
            NavigationStack { CreditsView() }
                .frame(width: 520, height: 560)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { showCredits = false } } }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            ProgressRing(progress: 0.72, accent: Theme.accent(for: .focus), lineWidth: 3) { EmptyView() }
                .frame(width: 22, height: 22)
            Text("PomoTunes").font(.title3.weight(.semibold))
            Spacer()
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .tracking(0.5)
            content()
        }
        .padding(12)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func isPreset(_ p: (String, Int, Int, Int)) -> Bool {
        let c = model.engine.config
        return c.focusMinutes == p.1 && c.breakMinutes == p.2 && c.pomodoroCount == p.3
    }

    private func symbol(for pick: MusicPick) -> String {
        switch pick.provider {
        case .youtubeMusic: return "play.rectangle"
        case .spotify: return "waveform"
        case .ambient: return "cloud.rain"
        case .library: return pick.url.path.contains("piano") ? "pianokeys" : "headphones"
        }
    }

    private var totalDescription: String {
        let minutes = model.engine.config.totalMinutes
        return minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min"
    }

    private func stepperRow(_ title: String, value: Binding<Int>, range: ClosedRange<Int>, unit: String, zeroLabel: String? = nil) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value.wrappedValue == 0 && zeroLabel != nil ? zeroLabel! : (unit.isEmpty ? "\(value.wrappedValue)" : "\(value.wrappedValue) \(unit)"))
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
