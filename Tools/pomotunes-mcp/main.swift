import Foundation

// pomotunes-mcp: an MCP server (stdio, JSON-RPC 2.0) that lets Claude Code and other assistants
// read and write PomoTunes tasks and drive the timer. It forwards every tool call to the running
// PomoTunes app over its localhost control API, launching the app if needed.
//
// Register once:  claude mcp add --scope user pomotunes -- /Applications/PomoTunes.app/Contents/MacOS/pomotunes-mcp

struct Control { var port: Int; var token: String }

func controlInfoURL() -> URL {
    let home = FileManager.default.homeDirectoryForCurrentUser
    // The app is sandboxed, so its Application Support lives inside its container.
    let container = home.appendingPathComponent("Library/Containers/com.brianyoung.pomotunes/Data/Library/Application Support/PomoTunes/control.json")
    if FileManager.default.fileExists(atPath: container.path) { return container }
    return home.appendingPathComponent("Library/Application Support/PomoTunes/control.json")
}

func readControl() -> Control? {
    guard let data = try? Data(contentsOf: controlInfoURL()),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let port = obj["port"] as? Int, let token = obj["token"] as? String else { return nil }
    return Control(port: port, token: token)
}

func appIsReachable(_ c: Control) -> Bool {
    let sem = DispatchSemaphore(value: 0)
    var ok = false
    var req = URLRequest(url: URL(string: "http://127.0.0.1:\(c.port)/status")!, timeoutInterval: 2)
    req.setValue("Bearer \(c.token)", forHTTPHeaderField: "Authorization")
    URLSession.shared.dataTask(with: req) { _, resp, _ in ok = (resp as? HTTPURLResponse)?.statusCode == 200; sem.signal() }.resume()
    sem.wait()
    return ok
}

/// Finds the app, launching it when it isn't running. Returns nil after ~15 s of trying.
func ensureApp() -> Control? {
    if let c = readControl(), appIsReachable(c) { return c }
    let open = Process()
    open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    open.arguments = ["-g", "-b", "com.brianyoung.pomotunes"]
    try? open.run()
    for _ in 0..<30 {
        Thread.sleep(forTimeInterval: 0.5)
        if let c = readControl(), appIsReachable(c) { return c }
    }
    return nil
}

func call(_ method: String, _ path: String, _ body: [String: Any]? = nil) throws -> Any {
    guard let c = ensureApp() else { throw NSError(domain: "pomotunes", code: 1, userInfo: [NSLocalizedDescriptionKey: "PomoTunes isn't running and couldn't be launched. Open the app and try again."]) }
    var req = URLRequest(url: URL(string: "http://127.0.0.1:\(c.port)\(path)")!, timeoutInterval: 10)
    req.httpMethod = method
    req.setValue("Bearer \(c.token)", forHTTPHeaderField: "Authorization")
    if let body {
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
    }
    let sem = DispatchSemaphore(value: 0)
    var result: Any = ["error": "no response"]
    var failure: Error?
    URLSession.shared.dataTask(with: req) { data, resp, err in
        if let err { failure = err }
        else if let data, let obj = try? JSONSerialization.jsonObject(with: data) { result = obj }
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400, failure == nil {
            failure = NSError(domain: "pomotunes", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode): \(result)"])
        }
        sem.signal()
    }.resume()
    sem.wait()
    if let failure { throw failure }
    return result
}

// MARK: MCP tool catalogue

let tools: [[String: Any]] = [
    ["name": "pomotunes_status", "description": "Current PomoTunes session: phase, time left, pomodoro N of M, current task, what's playing.",
     "inputSchema": ["type": "object", "properties": [:]]],
    ["name": "pomotunes_start", "description": "Start a Pomodoro session, optionally on a task and with custom lengths. If a session is already running, switches it to the task.",
     "inputSchema": ["type": "object", "properties": [
        "task_id": ["type": "integer", "description": "Task to run the session against (from pomotunes_list_tasks)."],
        "focus_minutes": ["type": "integer"], "break_minutes": ["type": "integer"], "pomodoros": ["type": "integer", "description": "How many rounds."]]]],
    ["name": "pomotunes_pause", "description": "Pause the running session.", "inputSchema": ["type": "object", "properties": [:]]],
    ["name": "pomotunes_resume", "description": "Resume a paused session.", "inputSchema": ["type": "object", "properties": [:]]],
    ["name": "pomotunes_skip", "description": "Skip to the next phase (focus → break or break → focus).", "inputSchema": ["type": "object", "properties": [:]]],
    ["name": "pomotunes_stop", "description": "End the session and return to setup.", "inputSchema": ["type": "object", "properties": [:]]],
    ["name": "pomotunes_next_track", "description": "Skip to the next music track.", "inputSchema": ["type": "object", "properties": [:]]],
    ["name": "pomotunes_list_tasks", "description": "List tasks. filter: open (default), today, done, all. Optional search text.",
     "inputSchema": ["type": "object", "properties": ["filter": ["type": "string", "enum": ["open", "today", "done", "all"]], "q": ["type": "string"], "limit": ["type": "integer"]]]],
    ["name": "pomotunes_get_task", "description": "One task with its notes.", "inputSchema": ["type": "object", "properties": ["task_id": ["type": "integer"]], "required": ["task_id"]]],
    ["name": "pomotunes_add_task", "description": "Create a task. Search first (pomotunes_list_tasks) to avoid duplicates.",
     "inputSchema": ["type": "object", "properties": [
        "title": ["type": "string"], "description": ["type": "string"], "priority": ["type": "integer", "description": "1 urgent … 4 low (default 3)"],
        "due_date": ["type": "string", "description": "YYYY-MM-DD"], "project": ["type": "string"], "tags": ["type": "array", "items": ["type": "string"]],
        "estimated_pomodoros": ["type": "integer"], "added_by": ["type": "string", "description": "Who is adding this, e.g. claude (default mcp)."]],
      "required": ["title"]]],
    ["name": "pomotunes_update_task", "description": "Change fields on a task. Only the fields you pass are changed.",
     "inputSchema": ["type": "object", "properties": [
        "task_id": ["type": "integer"], "title": ["type": "string"], "description": ["type": "string"], "priority": ["type": "integer"],
        "due_date": ["type": ["string", "null"]], "project": ["type": "string"], "tags": ["type": "array", "items": ["type": "string"]],
        "estimated_pomodoros": ["type": "integer"], "status": ["type": "string", "enum": ["todo", "doing", "done"]]],
      "required": ["task_id"]]],
    ["name": "pomotunes_complete_task", "description": "Mark a task done, with an optional closing note.",
     "inputSchema": ["type": "object", "properties": ["task_id": ["type": "integer"], "note": ["type": "string"], "added_by": ["type": "string"]], "required": ["task_id"]]],
    ["name": "pomotunes_add_note", "description": "Attach a note to a task (progress, links, decisions).",
     "inputSchema": ["type": "object", "properties": ["task_id": ["type": "integer"], "body": ["type": "string"], "added_by": ["type": "string"]], "required": ["task_id", "body"]]],
    ["name": "pomotunes_delete_task", "description": "Delete a task permanently.", "inputSchema": ["type": "object", "properties": ["task_id": ["type": "integer"]], "required": ["task_id"]]],
    ["name": "pomotunes_stats", "description": "Pomodoros and focus minutes today and this week, and the day streak.", "inputSchema": ["type": "object", "properties": [:]]],
    ["name": "pomotunes_open_window", "description": "Open the PomoTunes tasks window on the Mac.", "inputSchema": ["type": "object", "properties": [:]]],
]

func runTool(_ name: String, _ args: [String: Any]) throws -> Any {
    func id() throws -> Int {
        guard let v = args["task_id"] as? Int else { throw NSError(domain: "pomotunes", code: 2, userInfo: [NSLocalizedDescriptionKey: "task_id is required"]) }
        return v
    }
    switch name {
    case "pomotunes_status": return try call("GET", "/status")
    case "pomotunes_start": return try call("POST", "/session/start", args)
    case "pomotunes_pause": return try call("POST", "/session/pause")
    case "pomotunes_resume": return try call("POST", "/session/resume")
    case "pomotunes_skip": return try call("POST", "/session/skip")
    case "pomotunes_stop": return try call("POST", "/session/stop")
    case "pomotunes_next_track": return try call("POST", "/session/next-track")
    case "pomotunes_list_tasks":
        var q = "filter=\(args["filter"] as? String ?? "open")"
        if let s = args["q"] as? String, let enc = s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) { q += "&q=\(enc)" }
        if let l = args["limit"] as? Int { q += "&limit=\(l)" }
        return try call("GET", "/tasks?\(q)")
    case "pomotunes_get_task": return try call("GET", "/tasks/\(try id())")
    case "pomotunes_add_task": return try call("POST", "/tasks", args)
    case "pomotunes_update_task": var a = args; a.removeValue(forKey: "task_id"); return try call("PATCH", "/tasks/\(try id())", a)
    case "pomotunes_complete_task": return try call("POST", "/tasks/\(try id())/complete", args)
    case "pomotunes_add_note": return try call("POST", "/tasks/\(try id())/notes", args)
    case "pomotunes_delete_task": return try call("DELETE", "/tasks/\(try id())")
    case "pomotunes_stats": return try call("GET", "/stats")
    case "pomotunes_open_window": return try call("POST", "/window/open")
    default: throw NSError(domain: "pomotunes", code: 3, userInfo: [NSLocalizedDescriptionKey: "unknown tool \(name)"])
    }
}

// MARK: JSON-RPC over stdio (one JSON object per line)

func send(_ obj: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: obj) else { return }
    FileHandle.standardOutput.write(data)
    FileHandle.standardOutput.write(Data("\n".utf8))
}

func reply(_ id: Any, result: Any) { send(["jsonrpc": "2.0", "id": id, "result": result]) }
func replyError(_ id: Any, code: Int, message: String) { send(["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]]) }

setvbuf(stdout, nil, _IOLBF, 0)
while let line = readLine(strippingNewline: true) {
    guard !line.trimmingCharacters(in: .whitespaces).isEmpty,
          let data = line.data(using: .utf8),
          let msg = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let method = msg["method"] as? String else { continue }
    let id = msg["id"]
    let params = msg["params"] as? [String: Any] ?? [:]
    switch method {
    case "initialize":
        reply(id ?? NSNull(), result: ["protocolVersion": params["protocolVersion"] as? String ?? "2025-06-18",
                                       "capabilities": ["tools": [:]],
                                       "serverInfo": ["name": "pomotunes", "version": "1.0"],
                                       "instructions": "PomoTunes is a Pomodoro timer with tasks. Before adding a task, list tasks to avoid duplicates. When the user asks to work on something, start a session on that task. Tag what you add with added_by=claude."])
    case "notifications/initialized", "notifications/cancelled": break
    case "ping": reply(id ?? NSNull(), result: [:])
    case "tools/list": reply(id ?? NSNull(), result: ["tools": tools])
    case "tools/call":
        let name = params["name"] as? String ?? ""
        let args = params["arguments"] as? [String: Any] ?? [:]
        do {
            let result = try runTool(name, args)
            let text = String(decoding: (try? JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])) ?? Data(), as: UTF8.self)
            reply(id ?? NSNull(), result: ["content": [["type": "text", "text": text]]])
        } catch {
            reply(id ?? NSNull(), result: ["content": [["type": "text", "text": "Error: \(error.localizedDescription)"]], "isError": true])
        }
    default:
        if let id { replyError(id, code: -32601, message: "Method not found: \(method)") }
    }
}
