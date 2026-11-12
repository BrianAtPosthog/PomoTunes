import AppKit
import Foundation
import Observation
import PomoCore
import WidgetKit

/// Wires the platform-neutral engine to the Mac-specific pieces: music players, notifications,
/// and widget reloads. Views talk to this.
@MainActor @Observable
final class AppModel {
    static let shared = AppModel()

    let engine = PomodoroEngine()
    let library = MusicLibrary()
    let music = MusicController()
    private let breathingPanel = BreathingPanel()
    let tasks: TaskStore? = try? TaskStore(path: TaskStore.defaultPath())
    @ObservationIgnored private lazy var mainWindow = MainWindowController(model: self)
    @ObservationIgnored private lazy var control = ControlServer(model: self)
    let focusMode = FocusModeController()

    /// Cached task lists; call `reloadTasks()` after any change.
    private(set) var openTasks: [PomoTask] = []
    private(set) var doneTasks: [PomoTask] = []
    private(set) var stats = FocusStats()
    private(set) var recentLog: [PomodoroLog] = []
    var currentTask: PomoTask? { engine.state.taskID.flatMap { id in openTasks.first { $0.id == id } } }

    init() {
        engine.onEnterPhase = { [unowned self] phase in
            music.apply(phase: phase)
            if engine.config.dndDuringFocus { focusMode.set(phase == .focus) }
            if let window = BreathingWindow.current(state: engine.state, style: engine.config.breathing, seconds: engine.config.breathingSeconds, now: engine.now) {
                breathingPanel.show(window: window, engine: engine)
            } else {
                breathingPanel.close()
            }
        }
        engine.onPlaybackChange = { [unowned self] playing in
            music.setPlaying(playing)
            if engine.config.dndDuringFocus { focusMode.set(playing && engine.state.phase == .focus) }
        }
        engine.onNotify = { title, body in Notifier.shared.notify(title: title, body: body) }
        engine.onPublish = { _ in WidgetCenter.shared.reloadAllTimelines() }
        engine.onStop = { [unowned self] in music.stop(); breathingPanel.close(); focusMode.set(false) }
        engine.onFocusCompleted = { [unowned self] start, end, taskID in
            try? tasks?.logPomodoro(taskID: taskID, startedAt: start, endedAt: end)
            reloadTasks()
        }
        reloadTasks()
        engine.onCountdownTick = { [unowned self] left in
            if engine.config.fadeMusicAtEnd { music.setVolumeScale(Self.fadeScale(secondsLeft: left)) }
            if engine.config.countdownDings { Chime.shared.countdown(secondsLeft: left) }
            if ProcessInfo.processInfo.environment["POMOTUNES_LOG"] != nil { print("[chime] \(left)") }
        }
        control.start()
    }

    func startSession(taskID: Int64? = nil, taskTitle: String? = nil) {
        Notifier.shared.requestAuthorizationIfNeeded()
        music.prepare(focus: library.pick(id: engine.config.focusPickID),
                      breakPick: library.pick(id: engine.config.breakPickID),
                      loopSingleTrack: engine.config.loopSingleTrack)
        engine.start(taskID: taskID, taskTitle: taskTitle)
    }

    func skipTrack() { music.skipTrack() }

    // MARK: Tasks

    func reloadTasks() {
        guard let tasks else { return }
        openTasks = (try? tasks.tasks(.open)) ?? []
        doneTasks = (try? tasks.tasks(.done, limit: 200)) ?? []
        stats = (try? tasks.stats()) ?? FocusStats()
        recentLog = (try? tasks.recentPomodoros(limit: 30)) ?? []
    }

    @discardableResult
    func addTask(title: String, description: String = "", priority: Int = 3, dueDate: String? = nil,
                 project: String = "", tags: [String] = [], estimatedPomodoros: Int = 1, by: String = "me") -> PomoTask? {
        let t = PomoTask(title: title, description: description, priority: priority, dueDate: dueDate, project: project,
                         tags: tags, estimatedPomodoros: estimatedPomodoros, addedBy: by)
        let saved = try? tasks?.add(t)
        reloadTasks()
        return saved
    }

    func update(_ task: PomoTask) {
        try? tasks?.update(task)
        if engine.state.taskID == task.id { engine.setTask(id: task.id, title: task.title) }
        reloadTasks()
    }

    func complete(_ task: PomoTask, note: String? = nil, by: String = "me") {
        try? tasks?.complete(id: task.id, closingNote: note, by: by)
        if engine.state.taskID == task.id { engine.setTask(id: nil, title: nil) }
        reloadTasks()
    }

    func reopen(_ task: PomoTask) { try? tasks?.reopen(id: task.id); reloadTasks() }
    func delete(_ task: PomoTask) {
        try? tasks?.delete(id: task.id)
        if engine.state.taskID == task.id { engine.setTask(id: nil, title: nil) }
        reloadTasks()
    }

    /// Starts a session (with the saved durations and music) on a task, or switches a running
    /// session to it.
    func startSession(on task: PomoTask) {
        if engine.isActive {
            engine.setTask(id: task.id, title: task.title)
        } else {
            startSession(taskID: task.id, taskTitle: task.title)
        }
        var t = task
        if t.status == .todo { t.status = .doing; update(t) }
    }

    // MARK: Window

    func showMainWindow() { mainWindow.show() }

    /// 10 s left → 1.0 … 1 s left → 0.05: an ease-out so the drop is gentle at first.
    static func fadeScale(secondsLeft: Int) -> Float {
        let t = Float(max(0, min(10, secondsLeft))) / 10
        return max(0.05, t * t)
    }

    /// The onboarding demo: two short focus blocks with the built-in lo-fi around a 20-second break.
    func startDemo() {
        Notifier.shared.requestAuthorizationIfNeeded()
        music.prepare(focus: LibraryGenre.lofi.pick, breakPick: nil, loopSingleTrack: true)
        engine.startDemo()
    }
}
