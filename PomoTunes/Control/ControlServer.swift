import Foundation
import Network
import PomoCore

/// A tiny localhost HTTP+JSON server the MCP helper (and anything else local) talks to.
/// Bound to 127.0.0.1 only, bearer-token protected; the token and port are written to
/// Application Support/PomoTunes/control.json so the helper can find us.
@MainActor
final class ControlServer {
    private let model: AppModel
    private var listener: NWListener?
    private(set) var port: UInt16 = 0
    private let token: String
    private let infoURL: URL

    init(model: AppModel) {
        self.model = model
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!.appendingPathComponent("PomoTunes", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        infoURL = dir.appendingPathComponent("control.json")
        let tokenURL = dir.appendingPathComponent("control-token")
        if let t = try? String(contentsOf: tokenURL, encoding: .utf8), !t.isEmpty {
            token = t.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            token = Data((0..<24).map { _ in UInt8.random(in: 0...255) }).base64EncodedString().replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "+", with: "-")
            try? token.write(to: tokenURL, atomically: true, encoding: .utf8)
        }
    }

    func start(preferredPort: UInt16 = 3790) {
        for candidate in [preferredPort, 0] {
            do {
                let params = NWParameters.tcp
                params.requiredInterfaceType = .loopback
                params.allowLocalEndpointReuse = true
                let l = try NWListener(using: params, on: candidate == 0 ? .any : NWEndpoint.Port(rawValue: candidate)!)
                l.newConnectionHandler = { [weak self] conn in
                    conn.start(queue: .main)
                    MainActor.assumeIsolated { self?.receive(conn, buffer: Data()) }
                }
                l.stateUpdateHandler = { [weak self] state in
                    guard let self else { return }
                    if case .ready = state, let p = l.port?.rawValue {
                        MainActor.assumeIsolated {
                            self.port = p
                            self.writeInfo()
                        }
                    }
                }
                l.start(queue: .main)
                listener = l
                return
            } catch {
                continue
            }
        }
    }

    private func writeInfo() {
        let info: [String: Any] = ["port": Int(port), "token": token, "pid": ProcessInfo.processInfo.processIdentifier, "version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "dev"]
        if let data = try? JSONSerialization.data(withJSONObject: info) { try? data.write(to: infoURL) }
    }

    // MARK: HTTP plumbing (just enough for small JSON requests)

    private func receive(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            var buf = buffer
            if let data { buf.append(data) }
            if let request = Self.parse(buf) {
                MainActor.assumeIsolated {
                    let (status, body) = self.handle(request)
                    self.respond(conn, status: status, json: body)
                }
            } else if isComplete || error != nil || buf.count > 1_000_000 {
                conn.cancel()
            } else {
                self.receive(conn, buffer: buf)
            }
        }
    }

    private struct Request { var method: String; var path: String; var query: [String: String]; var headers: [String: String]; var body: Data }

    private static func parse(_ data: Data) -> Request? {
        guard let headerEnd = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        guard let head = String(data: data[data.startIndex..<headerEnd.lowerBound], encoding: .utf8) else { return nil }
        let lines = head.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return nil }
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else { return nil }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            if let i = line.firstIndex(of: ":") {
                headers[line[..<i].trimmingCharacters(in: .whitespaces).lowercased()] = line[line.index(after: i)...].trimmingCharacters(in: .whitespaces)
            }
        }
        let length = Int(headers["content-length"] ?? "0") ?? 0
        let bodyStart = headerEnd.upperBound
        guard data.count - bodyStart >= length else { return nil }
        let body = data[bodyStart..<(bodyStart + length)]
        let url = URLComponents(string: String(parts[1]))
        var query: [String: String] = [:]
        for item in url?.queryItems ?? [] { query[item.name] = item.value ?? "" }
        return Request(method: String(parts[0]), path: url?.path ?? String(parts[1]), query: query, headers: headers, body: Data(body))
    }

    private func respond(_ conn: NWConnection, status: Int, json: Any) {
        let body = (try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])) ?? Data("{}".utf8)
        let reason = status == 200 ? "OK" : (status == 401 ? "Unauthorized" : (status == 404 ? "Not Found" : "Bad Request"))
        var head = "HTTP/1.1 \(status) \(reason)\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        head.append(String(decoding: body, as: UTF8.self))
        conn.send(content: Data(head.utf8), completion: .contentProcessed { _ in conn.cancel() })
    }

    // MARK: Routes

    private func handle(_ r: Request) -> (Int, Any) {
        guard r.headers["authorization"] == "Bearer \(token)" else { return (401, ["error": "bad token"]) }
        let json = (try? JSONSerialization.jsonObject(with: r.body)) as? [String: Any] ?? [:]
        let engine = model.engine
        let seg = r.path.split(separator: "/").map(String.init)
        let m = r.method
        func taskID(_ i: Int) -> Int64? { seg.count > i ? Int64(seg[i]) : nil }

        if m == "GET", seg == ["status"] { return (200, statusJSON()) }
        if m == "POST", seg == ["window", "open"] { model.showMainWindow(); return (200, ["ok": true]) }
        if m == "POST", seg == ["session", "start"] {
            var task: PomoTask?
            if let id = json["task_id"] as? Int64 ?? (json["task_id"] as? Int).map(Int64.init) { task = try? model.tasks?.task(id: id) }
            if let minutes = json["focus_minutes"] as? Int { engine.config.focusMinutes = max(1, min(120, minutes)) }
            if let minutes = json["break_minutes"] as? Int { engine.config.breakMinutes = max(1, min(60, minutes)) }
            if let count = json["pomodoros"] as? Int { engine.config.pomodoroCount = max(1, min(16, count)) }
            if let task { model.startSession(on: task) } else if !engine.isActive { model.startSession() }
            return (200, statusJSON())
        }
        if m == "POST", seg == ["session", "pause"] { engine.pause(); return (200, statusJSON()) }
        if m == "POST", seg == ["session", "resume"] { engine.resume(); return (200, statusJSON()) }
        if m == "POST", seg == ["session", "skip"] { engine.skip(); return (200, statusJSON()) }
        if m == "POST", seg == ["session", "stop"] { engine.reset(); return (200, statusJSON()) }
        if m == "POST", seg == ["session", "next-track"] { model.skipTrack(); return (200, statusJSON()) }
        if m == "GET", seg == ["stats"] {
            let s = model.stats
            return (200, ["pomodoros_today": s.pomodorosToday, "minutes_today": s.secondsToday / 60, "pomodoros_this_week": s.pomodorosThisWeek,
                          "minutes_this_week": s.secondsThisWeek / 60, "streak_days": s.streakDays])
        }
        if m == "GET", seg == ["tasks"] {
            let filter: TaskStore.Filter = r.query["filter"] == "done" ? .done : (r.query["filter"] == "all" ? .all : (r.query["filter"] == "today" ? .today : .open))
            let list = (try? model.tasks?.tasks(filter, search: r.query["q"], limit: Int(r.query["limit"] ?? "") ?? 200)) ?? []
            return (200, ["tasks": list.map(Self.taskJSON)])
        }
        if m == "POST", seg == ["tasks"] {
            guard let title = (json["title"] as? String)?.trimmingCharacters(in: .whitespaces), !title.isEmpty else { return (400, ["error": "title required"]) }
            let t = model.addTask(title: title, description: json["description"] as? String ?? "", priority: json["priority"] as? Int ?? 3,
                                  dueDate: json["due_date"] as? String, project: json["project"] as? String ?? "",
                                  tags: (json["tags"] as? [String]) ?? [], estimatedPomodoros: json["estimated_pomodoros"] as? Int ?? 1,
                                  by: json["added_by"] as? String ?? "mcp")
            return t.map { (200, ["task": Self.taskJSON($0)]) } ?? (500, ["error": "could not save"])
        }
        if seg.count >= 2, seg[0] == "tasks", let id = taskID(1) {
            guard let existing = try? model.tasks?.task(id: id) else { return (404, ["error": "no such task"]) }
            if m == "GET", seg.count == 2 {
                let notes = (try? model.tasks?.notes(taskID: id)) ?? []
                return (200, ["task": Self.taskJSON(existing), "notes": notes.map { ["id": $0.id, "body": $0.body, "added_by": $0.addedBy, "created_at": Self.iso($0.createdAt)] }])
            }
            if m == "PATCH", seg.count == 2 {
                var t = existing
                if let v = json["title"] as? String { t.title = v }
                if let v = json["description"] as? String { t.description = v }
                if let v = json["priority"] as? Int { t.priority = max(1, min(4, v)) }
                if json.keys.contains("due_date") { t.dueDate = json["due_date"] as? String }
                if let v = json["project"] as? String { t.project = v }
                if let v = json["tags"] as? [String] { t.tags = v }
                if let v = json["estimated_pomodoros"] as? Int { t.estimatedPomodoros = max(1, v) }
                if let v = json["status"] as? String, let s = PomoTask.Status(rawValue: v) { t.status = s; t.completedAt = s == .done ? Date() : nil }
                model.update(t)
                return (200, ["task": Self.taskJSON(t)])
            }
            if m == "DELETE", seg.count == 2 { model.delete(existing); return (200, ["ok": true]) }
            if m == "POST", seg.count == 3, seg[2] == "complete" {
                model.complete(existing, note: json["note"] as? String, by: json["added_by"] as? String ?? "mcp")
                return (200, ["task": Self.taskJSON((try? model.tasks?.task(id: id)) ?? existing)])
            }
            if m == "POST", seg.count == 3, seg[2] == "reopen" { model.reopen(existing); return (200, ["ok": true]) }
            if m == "POST", seg.count == 3, seg[2] == "notes" {
                guard let body = (json["body"] as? String)?.trimmingCharacters(in: .whitespaces), !body.isEmpty else { return (400, ["error": "body required"]) }
                guard let note = try? model.tasks?.addNote(taskID: id, body: body, by: json["added_by"] as? String ?? "mcp") else { return (500, ["error": "could not save"]) }
                model.reloadTasks()
                return (200, ["note": ["id": note.id, "body": note.body]])
            }
        }
        return (404, ["error": "no route \(r.method) \(r.path)"])
    }

    private func statusJSON() -> [String: Any] {
        let s = model.engine.state
        var out: [String: Any] = ["phase": s.phase.rawValue, "running": s.isRunning, "remaining_seconds": model.engine.remainingSeconds,
                                  "current_pomodoro": s.currentPomodoro, "total_pomodoros": s.totalPomodoros,
                                  "now_playing": model.music.nowPlaying, "music_status": model.music.status,
                                  "focus_minutes": model.engine.config.focusMinutes, "break_minutes": model.engine.config.breakMinutes]
        if let id = s.taskID { out["task_id"] = id; out["task_title"] = s.taskTitle ?? "" }
        if let end = s.phaseEnd { out["phase_ends_at"] = Self.iso(end) }
        return out
    }

    static func taskJSON(_ t: PomoTask) -> [String: Any] {
        var d: [String: Any] = ["id": t.id, "title": t.title, "description": t.description, "status": t.status.rawValue, "priority": t.priority,
                                "project": t.project, "tags": t.tags, "estimated_pomodoros": t.estimatedPomodoros,
                                "completed_pomodoros": t.completedPomodoros, "focus_minutes": t.focusSeconds / 60, "added_by": t.addedBy,
                                "created_at": iso(t.createdAt), "updated_at": iso(t.updatedAt)]
        if let due = t.dueDate { d["due_date"] = due }
        if let c = t.completedAt { d["completed_at"] = iso(c) }
        return d
    }

    static func iso(_ d: Date) -> String { ISO8601DateFormatter().string(from: d) }
}
