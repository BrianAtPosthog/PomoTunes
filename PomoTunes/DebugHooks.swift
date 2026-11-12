import AppKit
import PomoCore
import SwiftUI
import WidgetKit

/// Developer conveniences driven by environment variables, used to exercise the app from a
/// terminal without clicking through the menu bar:
///
///   POMOTUNES_AUTOSTART="focusSec,breakSec,count[,focusURL[,breakURL]]"  start a session immediately
///   POMOTUNES_PAUSE_AT=seconds                            pause 5s into that, resume 5s later
///   POMOTUNES_SNAPSHOT_DIR=/some/dir                      render the main views to PNGs
///   POMOTUNES_EXIT_AFTER=seconds                          quit after N seconds
///
/// Normal launches (no variables set) do nothing here.
enum DebugHooks {
    @MainActor static func runIfRequested() {
        let env = ProcessInfo.processInfo.environment
        guard env["POMOTUNES_AUTOSTART"] != nil || env["POMOTUNES_SNAPSHOT_DIR"] != nil || env["POMOTUNES_EXIT_AFTER"] != nil else { return }
        setlinebuf(stdout)   // so logs show up immediately when piped to a file
        if env["POMOTUNES_RESET_ONBOARDING"] != nil { Onboarding.seen = false }
        if env["POMOTUNES_PROBE_SHORTCUTS"] != nil {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            p.arguments = ["list"]
            let out = Pipe(); p.standardOutput = out; p.standardError = out
            do { try p.run(); p.waitUntilExit()
                 let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                 print("[probe] shortcuts list exit=\(p.terminationStatus) lines=\(text.split(separator: "\n").count) first=\(text.split(separator: "\n").first.map(String.init) ?? "-")")
            } catch { print("[probe] shortcuts failed: \(error)") }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let model = AppModel.shared
            let engine = model.engine
            if let dir = env["POMOTUNES_SNAPSHOT_DIR"] { snapshot(model: model, to: dir) }
            if let spec = env["POMOTUNES_AUTOSTART"] { autostart(model: model, spec: spec) }
            if let g = LibraryGenre(rawValue: env["POMOTUNES_DOWNLOAD_LIBRARY"] ?? "") {
                LibraryStore.shared.download(g)
                Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
                    MainActor.assumeIsolated { print("[debug] library \(g.rawValue): \(LibraryStore.shared.state[g] ?? .idle) available=\(LibraryStore.shared.availableTracks(g).count)/\(g.tracks.count)") }
                }
            }
            if let s = env["POMOTUNES_EXIT_AFTER"], let secs = Double(s) {
                DispatchQueue.main.asyncAfter(deadline: .now() + secs) {
                    for w in NSApp.windows {
                        print("[debug] window \(type(of: w)) visible=\(w.isVisible) frame=\(w.frame) title=\(w.title)")
                    }
                    print("[debug] activationPolicy=\(NSApp.activationPolicy().rawValue)")
                    NSApp.terminate(nil)
                }
            }
        }
    }

    @MainActor private static func autostart(model: AppModel, spec: String) {
        let engine = model.engine
        let parts = spec.split(separator: ",", maxSplits: 4).map(String.init)
        guard parts.count >= 3, let f = Int(parts[0]), let b = Int(parts[1]), let n = Int(parts[2]) else {
            print("[debug] bad POMOTUNES_AUTOSTART spec"); return
        }
        engine.debugDurations = (f, b)
        engine.config.pomodoroCount = n
        if let style = BreathingStyle(rawValue: ProcessInfo.processInfo.environment["POMOTUNES_BREATHING"] ?? "") {
            engine.config.breathing = style
            engine.config.breathingSeconds = Int(ProcessInfo.processInfo.environment["POMOTUNES_BREATHING_SECONDS"] ?? "") ?? 40
        }
        engine.config.focusPickID = nil
        var taskID: Int64? = nil, taskTitle: String? = nil
        if let title = ProcessInfo.processInfo.environment["POMOTUNES_TASK"], let t = model.addTask(title: title, by: "debug") {
            taskID = t.id; taskTitle = t.title
            print("[debug] task #\(t.id) '\(t.title)' db=\(model.tasks?.path ?? "-")")
        }
        engine.config.breakPickID = nil
        if parts.count >= 4, let pick = model.library.add(parts[3]) { engine.config.focusPickID = pick.id }
        if parts.count >= 5, let pick = model.library.add(parts[4]) { engine.config.breakPickID = pick.id }
        if let at = Double(ProcessInfo.processInfo.environment["POMOTUNES_PAUSE_AT"] ?? "") {
            DispatchQueue.main.asyncAfter(deadline: .now() + at) { engine.pause() }
            DispatchQueue.main.asyncAfter(deadline: .now() + at + 5) { engine.resume() }
        }
        let publish = engine.onPublish
        engine.onPublish = { state in
            publish?(state)
            print("[debug] state phase=\(state.phase.rawValue) running=\(state.isRunning) remaining=\(state.remaining()) pomodoro=\(state.currentPomodoro)/\(state.totalPomodoros) group=\(AppGroup.identifier ?? "none")")
        }
        if let s = ProcessInfo.processInfo.environment["POMOTUNES_SKIP_TRACK_AT"], let at = Double(s) {
            DispatchQueue.main.asyncAfter(deadline: .now() + at) { model.skipTrack(); print("[debug] skip track") }
        }
        if let taskID { model.startSession(taskID: taskID, taskTitle: taskTitle) } else { model.startSession() }
        if ProcessInfo.processInfo.environment["POMOTUNES_OPEN_WINDOW"] != nil { model.showMainWindow() }
        let logFocus = model.engine.onFocusCompleted
        model.engine.onFocusCompleted = { [weak model] start, end, task in
            logFocus?(start, end, task)   // the app's own logging
            print("[debug] focus logged: \(Int(end.timeIntervalSince(start)))s task=\(task.map(String.init) ?? "none") stats today=\(model?.stats.pomodorosToday ?? -1)")
        }
        // Periodically report music state so playback can be verified from the log.
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
            MainActor.assumeIsolated {
                print("[debug] t=\(formatClock(engine.remainingSeconds)) phase=\(engine.state.phase.rawValue) running=\(engine.state.isRunning) music=\(model.music.status) other=\(model.music.inactiveStatus) fade=\(engine.remainingSeconds <= 10 && engine.config.fadeMusicAtEnd ? String(format: "%.2f", AppModel.fadeScale(secondsLeft: engine.remainingSeconds)) : "1") ♪ \(model.music.nowPlaying)")
            }
        }
    }

    /// Renders the setup view, the running view, and the widget at both sizes to PNG files.
    @MainActor private static func snapshot(model: AppModel, to dir: String) {
        // The app is sandboxed, so arbitrary paths are refused; fall back to the sandbox container.
        var url = URL(fileURLWithPath: dir, isDirectory: true)
        if !FileManager.default.isWritableFile(atPath: dir) {
            url = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true).appendingPathComponent("Snapshots", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        print("[debug] snapshots go to \(url.path)")
        var running = TimerState.preview
        running.isRunning = false
        running.remainingSeconds = 14 * 60 + 32

        func write<V: View>(_ view: V, name: String, size: CGSize) {
            let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
            renderer.scale = 2
            if let img = renderer.nsImage, let tiff = img.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
                do { try png.write(to: url.appendingPathComponent("\(name).png")); print("[debug] wrote \(name).png") }
                catch { print("[debug] could not write \(name).png: \(error.localizedDescription)") }
            } else {
                print("[debug] failed to render \(name)")
            }
        }
        // Note: ImageRenderer draws SwiftUI content only; AppKit-backed controls (steppers, pickers,
        // text fields, progress bars) show up as placeholders. Use Xcode previews for those.
        write(SetupView().environment(model), name: "setup", size: CGSize(width: 320, height: 520))
        write(SessionView(previewState: running).environment(model), name: "session", size: CGSize(width: 320, height: 300))
        write(SessionWidgetView(state: running).padding(16), name: "widget-small", size: CGSize(width: 170, height: 170))
        write(SessionWidgetView(state: running, familyOverride: .systemMedium).padding(16), name: "widget-medium", size: CGSize(width: 364, height: 170))
        write(SessionWidgetView(state: TimerState()).padding(16), name: "widget-idle", size: CGSize(width: 170, height: 170))
    }
}
