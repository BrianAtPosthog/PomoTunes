import AppKit
import PomoCore
import SwiftUI

/// The full window: tasks on the left, the running session and task details on the right.
/// Opening it shows a Dock icon (so Cmd-Tab works); closing it hides the icon again unless the
/// "show Dock icon" setting is on.
@MainActor
final class MainWindowController: NSObject, NSWindowDelegate {
    private let model: AppModel
    private var window: NSWindow?

    init(model: AppModel) { self.model = model }

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 620),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "PomoTunes"
            w.titlebarAppearsTransparent = true
            w.toolbarStyle = .unified
            w.isReleasedWhenClosed = false
            w.contentViewController = NSHostingController(rootView: MainView().environment(model))
            w.setFrameAutosaveName("MainWindow")
            w.minSize = NSSize(width: 760, height: 480)
            w.delegate = self
            w.center()
            window = w
        }
        NSApp.setActivationPolicy(.regular)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        if !model.engine.config.showDockIcon { NSApp.setActivationPolicy(.accessory) }
    }
}

private enum Section: String, CaseIterable, Identifiable {
    case today = "Today", open = "Up next", done = "Done", stats = "Stats"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .today: return "sun.max"
        case .open: return "list.bullet"
        case .done: return "checkmark.circle"
        case .stats: return "chart.bar"
        }
    }
}

struct MainView: View {
    @Environment(AppModel.self) private var model
    @State private var section: Section = .today
    @State private var selectedTaskID: Int64?
    @State private var newTitle = ""

    var body: some View {
        NavigationSplitView {
            List(Section.allCases, selection: $section) { s in
                Label(s.rawValue, systemImage: s.symbol).tag(s)
            }
            .navigationSplitViewColumnWidth(min: 150, ideal: 170, max: 220)
        } content: {
            VStack(spacing: 0) {
                if section != .stats {
                    quickAdd
                    Divider()
                }
                switch section {
                case .today: taskList(model.openTasks.filter { $0.isDueToday || $0.isOverdue || $0.status == .doing || $0.id == model.engine.state.taskID })
                case .open: taskList(model.openTasks)
                case .done: taskList(model.doneTasks)
                case .stats: StatsView()
                }
            }
            .navigationSplitViewColumnWidth(min: 280, ideal: 340)
        } detail: {
            VStack(spacing: 0) {
                SessionStrip()
                Divider()
                if let id = selectedTaskID, let task = (model.openTasks + model.doneTasks).first(where: { $0.id == id }) {
                    TaskDetailView(task: task)
                } else {
                    ContentUnavailableView("Pick a task", systemImage: "checklist", description: Text("Select a task to see details, or press Start on one to run a pomodoro on it."))
                }
            }
        }
        .navigationTitle("PomoTunes")
        .frame(minWidth: 760, minHeight: 480)
        .onAppear { model.reloadTasks() }
    }

    private var quickAdd: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus.circle.fill").foregroundStyle(Theme.accent(for: .focus))
            TextField("Add a task…", text: $newTitle)
                .textFieldStyle(.plain)
                .onSubmit {
                    let t = newTitle.trimmingCharacters(in: .whitespaces)
                    guard !t.isEmpty else { return }
                    if let saved = model.addTask(title: t, dueDate: section == .today ? PomoTask.dayString(Date()) : nil) { selectedTaskID = saved.id }
                    newTitle = ""
                }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
    }

    private func taskList(_ tasks: [PomoTask]) -> some View {
        List(tasks, selection: $selectedTaskID) { task in
            TaskRow(task: task)
                .tag(task.id)
                .contextMenu {
                    Button("Start pomodoro") { model.startSession(on: task) }
                    if task.isOpen { Button("Complete") { model.complete(task) } } else { Button("Reopen") { model.reopen(task) } }
                    Divider()
                    Button("Delete", role: .destructive) { model.delete(task) }
                }
        }
        .listStyle(.inset)
        .overlay {
            if tasks.isEmpty {
                ContentUnavailableView(section == .done ? "Nothing finished yet" : "No tasks here", systemImage: section.symbol)
            }
        }
    }
}

struct TaskRow: View {
    @Environment(AppModel.self) private var model
    let task: PomoTask

    var body: some View {
        HStack(spacing: 10) {
            Button {
                task.isOpen ? model.complete(task) : model.reopen(task)
            } label: {
                Image(systemName: task.isOpen ? "circle" : "checkmark.circle.fill")
                    .foregroundStyle(task.isOpen ? .secondary : Theme.accent(for: .finished))
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(task.title).lineLimit(1).strikethrough(!task.isOpen)
                    if model.engine.state.taskID == task.id, model.engine.isActive {
                        Image(systemName: "timer").foregroundStyle(Theme.accent(for: model.engine.state.phase)).font(.caption)
                    }
                }
                HStack(spacing: 8) {
                    if task.priority <= 2 { Text(task.priority == 1 ? "Urgent" : "High").foregroundStyle(.orange) }
                    if let due = task.dueDate { Text(task.isOverdue ? "Overdue · \(due)" : due).foregroundStyle(task.isOverdue ? .red : .secondary) }
                    if !task.project.isEmpty { Text(task.project) }
                    Text("🍅 \(task.completedPomodoros)/\(task.estimatedPomodoros)")
                    if task.addedBy != "me" { Text(task.addedBy).padding(.horizontal, 5).background(.quaternary, in: Capsule()) }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if task.isOpen {
                Button {
                    model.startSession(on: task)
                } label: { Image(systemName: "play.fill") }
                    .buttonStyle(.borderless)
                    .help("Start a pomodoro on this task")
            }
        }
        .padding(.vertical, 2)
    }
}

/// The session at a glance across the top of the detail column.
struct SessionStrip: View {
    @Environment(AppModel.self) private var model
    private var engine: PomodoroEngine { model.engine }
    private var accent: Color { Theme.accent(for: engine.state.phase) }

    var body: some View {
        HStack(spacing: 16) {
            ProgressRing(progress: engine.isActive ? engine.phaseProgress : 0, accent: accent, lineWidth: 6) {
                Text(engine.isActive ? formatClock(engine.remainingSeconds) : "--:--")
                    .font(Theme.countdownFont(size: 18)).monospacedDigit()
            }
            .frame(width: 72, height: 72)
            VStack(alignment: .leading, spacing: 4) {
                if engine.isActive {
                    HStack(spacing: 6) {
                        Label(engine.state.phase.title, systemImage: engine.state.phase.symbolName).foregroundStyle(accent)
                        if !engine.state.isRunning { Pill(text: "Paused") }
                        Text("\(engine.state.currentPomodoro) of \(engine.state.totalPomodoros)").foregroundStyle(.secondary)
                    }
                    .font(.headline)
                    Text(engine.state.taskTitle ?? "No task").lineLimit(1)
                    if !model.music.nowPlaying.isEmpty {
                        Label(model.music.nowPlaying, systemImage: "music.note").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                } else if engine.state.phase == .finished {
                    Text("Session complete").font(.headline)
                    Text("\(engine.state.totalPomodoros) pomodoros done.").foregroundStyle(.secondary)
                } else {
                    Text("No session running").font(.headline)
                    Text("Press ▶ on a task, or Start in the menu bar.").foregroundStyle(.secondary)
                }
            }
            Spacer()
            HStack(spacing: 8) {
                if engine.isActive {
                    Button { engine.togglePause() } label: { Image(systemName: engine.state.isRunning ? "pause.fill" : "play.fill") }
                        .buttonStyle(.borderedProminent).tint(accent)
                    Button { engine.skip() } label: { Image(systemName: "forward.end.fill") }
                    Button(role: .destructive) { engine.reset() } label: { Image(systemName: "stop.fill") }
                } else if engine.state.phase == .finished {
                    Button("New session") { engine.reset() }
                } else {
                    Button("Start without a task") { model.startSession() }
                }
            }
            .controlSize(.large)
        }
        .padding(16)
        .background(Theme.background)
    }
}

struct TaskDetailView: View {
    @Environment(AppModel.self) private var model
    let task: PomoTask
    @State private var draft: PomoTask
    @State private var noteText = ""
    @State private var notes: [TaskNote] = []

    init(task: PomoTask) {
        self.task = task
        _draft = State(initialValue: task)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                TextField("Title", text: $draft.title)
                    .font(.title2.weight(.semibold))
                    .textFieldStyle(.plain)
                    .onSubmit(save)
                TextEditor(text: $draft.description)
                    .font(.body)
                    .frame(minHeight: 80)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
                    GridRow {
                        Text("Priority").foregroundStyle(.secondary)
                        Picker("", selection: $draft.priority) {
                            Text("1 · Urgent").tag(1); Text("2 · High").tag(2); Text("3 · Normal").tag(3); Text("4 · Low").tag(4)
                        }.labelsHidden().frame(width: 140)
                        Text("Estimate").foregroundStyle(.secondary)
                        Stepper("\(draft.estimatedPomodoros) 🍅", value: $draft.estimatedPomodoros, in: 1...40).frame(width: 110)
                    }
                    GridRow {
                        Text("Due").foregroundStyle(.secondary)
                        DueField(dueDate: $draft.dueDate)
                        Text("Project").foregroundStyle(.secondary)
                        TextField("", text: $draft.project).frame(width: 160)
                    }
                    GridRow {
                        Text("Tags").foregroundStyle(.secondary)
                        TextField("comma, separated", text: Binding(
                            get: { draft.tags.joined(separator: ", ") },
                            set: { draft.tags = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }))
                        .gridCellColumns(3)
                    }
                }
                .font(.callout)

                HStack(spacing: 8) {
                    Button(action: save) { Label("Save", systemImage: "checkmark") }
                        .disabled(draft == task)
                    if task.isOpen {
                        Button { model.startSession(on: task) } label: { Label(model.engine.isActive ? "Switch to this task" : "Start pomodoro", systemImage: "play.fill") }
                            .buttonStyle(.borderedProminent).tint(Theme.accent(for: .focus))
                        Button { model.complete(task) } label: { Label("Complete", systemImage: "checkmark.circle") }
                    } else {
                        Button { model.reopen(task) } label: { Label("Reopen", systemImage: "arrow.uturn.backward") }
                    }
                    Spacer()
                    Text("\(task.completedPomodoros) of \(task.estimatedPomodoros) pomodoros · \(task.focusSeconds / 60) min focused")
                        .font(.caption).foregroundStyle(.secondary)
                }

                Divider()
                Text("Notes").font(.headline)
                HStack {
                    TextField("Add a note…", text: $noteText).textFieldStyle(.roundedBorder).onSubmit(addNote)
                    Button("Add", action: addNote).disabled(noteText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                ForEach(notes) { note in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(note.body)
                        Text("\(note.addedBy) · \(note.createdAt.formatted(date: .abbreviated, time: .shortened))").font(.caption2).foregroundStyle(.secondary)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
                }
                Text("Added by \(task.addedBy) · \(task.createdAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .onAppear(perform: loadNotes)
        .onChange(of: task) { _, new in draft = new; loadNotes() }
    }

    private func save() { model.update(draft) }
    private func loadNotes() { notes = (try? model.tasks?.notes(taskID: task.id)) ?? [] }
    private func addNote() {
        let body = noteText.trimmingCharacters(in: .whitespaces)
        guard !body.isEmpty else { return }
        _ = try? model.tasks?.addNote(taskID: task.id, body: body)
        noteText = ""
        loadNotes()
        model.reloadTasks()
    }
}

/// "YYYY-MM-DD" text with quick buttons.
struct DueField: View {
    @Binding var dueDate: String?

    var body: some View {
        HStack(spacing: 6) {
            TextField("none", text: Binding(get: { dueDate ?? "" }, set: { dueDate = $0.isEmpty ? nil : $0 }))
                .frame(width: 100)
            Button("Today") { dueDate = PomoTask.dayString(Date()) }.controlSize(.small)
            Button("Tomorrow") { dueDate = PomoTask.dayString(Date().addingTimeInterval(86400)) }.controlSize(.small)
            if dueDate != nil { Button("Clear") { dueDate = nil }.controlSize(.small) }
        }
    }
}

struct StatsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let s = model.stats
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    statTile("Today", "\(s.pomodorosToday)", "\(s.secondsToday / 60) min")
                    statTile("This week", "\(s.pomodorosThisWeek)", "\(s.secondsThisWeek / 60) min")
                    statTile("Streak", "\(s.streakDays)", s.streakDays == 1 ? "day" : "days")
                }
                Text("Recent pomodoros").font(.headline)
                if model.recentLog.isEmpty {
                    Text("Finish a focus block and it shows up here.").foregroundStyle(.secondary)
                }
                ForEach(model.recentLog) { log in
                    HStack {
                        Text(log.endedAt.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.secondary).frame(width: 150, alignment: .leading)
                        Text(log.taskID.flatMap { id in (model.openTasks + model.doneTasks).first { $0.id == id }?.title } ?? "No task").lineLimit(1)
                        Spacer()
                        Text("\(log.seconds / 60) min").foregroundStyle(.secondary)
                    }
                    .font(.callout)
                }
            }
            .padding(20)
        }
    }

    private func statTile(_ title: String, _ value: String, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(Theme.countdownFont(size: 34))
            Text(unit).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
    }
}
