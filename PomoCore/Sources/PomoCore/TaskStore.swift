import Foundation
import SQLite3

/// SQLite-backed task list and pomodoro log. Single file, no server. Not thread-safe: use it from
/// one actor (the apps use it from the main actor).
public final class TaskStore {
    private var db: OpaquePointer?
    public let path: String

    public enum StoreError: Error { case open(String), sql(String) }

    /// Opens (and creates/migrates) the database at `path`. Pass ":memory:" for tests.
    public init(path: String) throws {
        self.path = path
        if path != ":memory:" {
            try? FileManager.default.createDirectory(at: URL(fileURLWithPath: path).deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        guard sqlite3_open(path, &db) == SQLITE_OK else { throw StoreError.open(String(cString: sqlite3_errmsg(db))) }
        try exec("PRAGMA journal_mode=WAL")
        try exec("PRAGMA foreign_keys=ON")
        try migrate()
    }

    deinit { sqlite3_close(db) }

    /// Default location: the App Group container, so widgets (and later the phone) can read it.
    public static func defaultPath() -> String {
        let base: URL
        if let id = AppGroup.identifier, let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) {
            base = url
        } else {
            base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!.appendingPathComponent("PomoTunes")
        }
        return base.appendingPathComponent("tasks.sqlite").path
    }

    private func migrate() throws {
        try exec("""
        CREATE TABLE IF NOT EXISTS tasks (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          description TEXT NOT NULL DEFAULT '',
          status TEXT NOT NULL DEFAULT 'todo',
          priority INTEGER NOT NULL DEFAULT 3,
          due_date TEXT,
          project TEXT NOT NULL DEFAULT '',
          tags TEXT NOT NULL DEFAULT '',
          estimated_pomodoros INTEGER NOT NULL DEFAULT 1,
          completed_pomodoros INTEGER NOT NULL DEFAULT 0,
          focus_seconds INTEGER NOT NULL DEFAULT 0,
          added_by TEXT NOT NULL DEFAULT 'me',
          created_at REAL NOT NULL,
          updated_at REAL NOT NULL,
          completed_at REAL,
          sort_order INTEGER NOT NULL DEFAULT 0
        );
        CREATE TABLE IF NOT EXISTS notes (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
          body TEXT NOT NULL,
          added_by TEXT NOT NULL DEFAULT 'me',
          created_at REAL NOT NULL
        );
        CREATE TABLE IF NOT EXISTS pomodoros (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          task_id INTEGER REFERENCES tasks(id) ON DELETE SET NULL,
          started_at REAL NOT NULL,
          ended_at REAL NOT NULL,
          seconds INTEGER NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_tasks_status ON tasks(status, sort_order);
        CREATE INDEX IF NOT EXISTS idx_pomodoros_ended ON pomodoros(ended_at);
        """)
    }

    // MARK: Tasks

    @discardableResult
    public func add(_ task: PomoTask) throws -> PomoTask {
        let now = Date()
        let order = (try scalarInt("SELECT COALESCE(MAX(sort_order), 0) + 1 FROM tasks")) ?? 1
        try run("""
        INSERT INTO tasks (title, description, status, priority, due_date, project, tags, estimated_pomodoros,
                           completed_pomodoros, focus_seconds, added_by, created_at, updated_at, completed_at, sort_order)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        """, [.text(task.title), .text(task.description), .text(task.status.rawValue), .int(task.priority),
              task.dueDate.map { .text($0) } ?? .null, .text(task.project), .text(task.tags.joined(separator: ",")),
              .int(task.estimatedPomodoros), .int(task.completedPomodoros), .int(task.focusSeconds), .text(task.addedBy),
              .real(now.timeIntervalSince1970), .real(now.timeIntervalSince1970),
              task.completedAt.map { .real($0.timeIntervalSince1970) } ?? .null, .int(order)])
        var saved = task
        saved.id = sqlite3_last_insert_rowid(db)
        saved.createdAt = now
        saved.updatedAt = now
        saved.sortOrder = order
        return saved
    }

    public func update(_ task: PomoTask) throws {
        try run("""
        UPDATE tasks SET title=?, description=?, status=?, priority=?, due_date=?, project=?, tags=?, estimated_pomodoros=?,
               completed_pomodoros=?, focus_seconds=?, updated_at=?, completed_at=?, sort_order=? WHERE id=?
        """, [.text(task.title), .text(task.description), .text(task.status.rawValue), .int(task.priority),
              task.dueDate.map { .text($0) } ?? .null, .text(task.project), .text(task.tags.joined(separator: ",")),
              .int(task.estimatedPomodoros), .int(task.completedPomodoros), .int(task.focusSeconds),
              .real(Date().timeIntervalSince1970), task.completedAt.map { .real($0.timeIntervalSince1970) } ?? .null,
              .int(task.sortOrder), .int64(task.id)])
    }

    public func complete(id: Int64, closingNote: String? = nil, by: String = "me") throws {
        try run("UPDATE tasks SET status='done', completed_at=?, updated_at=? WHERE id=?",
                [.real(Date().timeIntervalSince1970), .real(Date().timeIntervalSince1970), .int64(id)])
        if let closingNote, !closingNote.isEmpty { try addNote(taskID: id, body: closingNote, by: by) }
    }

    public func reopen(id: Int64) throws {
        try run("UPDATE tasks SET status='todo', completed_at=NULL, updated_at=? WHERE id=?", [.real(Date().timeIntervalSince1970), .int64(id)])
    }

    public func delete(id: Int64) throws {
        try run("DELETE FROM tasks WHERE id=?", [.int64(id)])
    }

    public func task(id: Int64) throws -> PomoTask? {
        try query("SELECT * FROM tasks WHERE id=?", [.int64(id)], map: Self.taskRow).first
    }

    public enum Filter: Sendable { case open, done, all, today }

    public func tasks(_ filter: Filter = .open, search: String? = nil, limit: Int = 500) throws -> [PomoTask] {
        var sql = "SELECT * FROM tasks"
        var clauses: [String] = []
        var binds: [Bind] = []
        switch filter {
        case .open: clauses.append("status != 'done'")
        case .done: clauses.append("status = 'done'")
        case .today: clauses.append("status != 'done' AND (due_date <= ? OR status = 'doing')"); binds.append(.text(PomoTask.dayString(Date())))
        case .all: break
        }
        if let search, !search.isEmpty {
            clauses.append("(title LIKE ? OR description LIKE ? OR project LIKE ? OR tags LIKE ?)")
            let like = "%\(search)%"
            binds += [.text(like), .text(like), .text(like), .text(like)]
        }
        if !clauses.isEmpty { sql += " WHERE " + clauses.joined(separator: " AND ") }
        sql += filter == .done ? " ORDER BY completed_at DESC" : " ORDER BY CASE status WHEN 'doing' THEN 0 ELSE 1 END, priority ASC, COALESCE(due_date, '9999') ASC, sort_order ASC"
        sql += " LIMIT \(limit)"
        return try query(sql, binds, map: Self.taskRow)
    }

    // MARK: Notes

    @discardableResult
    public func addNote(taskID: Int64, body: String, by: String = "me") throws -> TaskNote {
        let now = Date()
        try run("INSERT INTO notes (task_id, body, added_by, created_at) VALUES (?,?,?,?)",
                [.int64(taskID), .text(body), .text(by), .real(now.timeIntervalSince1970)])
        try run("UPDATE tasks SET updated_at=? WHERE id=?", [.real(now.timeIntervalSince1970), .int64(taskID)])
        return TaskNote(id: sqlite3_last_insert_rowid(db), taskID: taskID, body: body, addedBy: by, createdAt: now)
    }

    public func notes(taskID: Int64) throws -> [TaskNote] {
        try query("SELECT id, task_id, body, added_by, created_at FROM notes WHERE task_id=? ORDER BY created_at DESC", [.int64(taskID)]) { s in
            TaskNote(id: sqlite3_column_int64(s, 0), taskID: sqlite3_column_int64(s, 1), body: Self.text(s, 2),
                     addedBy: Self.text(s, 3), createdAt: Date(timeIntervalSince1970: sqlite3_column_double(s, 4)))
        }
    }

    // MARK: Pomodoro log + stats

    /// Records a finished focus block and, if it was on a task, bumps that task's counters.
    @discardableResult
    public func logPomodoro(taskID: Int64?, startedAt: Date, endedAt: Date) throws -> PomodoroLog {
        let seconds = Int(endedAt.timeIntervalSince(startedAt))
        try run("INSERT INTO pomodoros (task_id, started_at, ended_at, seconds) VALUES (?,?,?,?)",
                [taskID.map { .int64($0) } ?? .null, .real(startedAt.timeIntervalSince1970), .real(endedAt.timeIntervalSince1970), .int(seconds)])
        if let taskID {
            try run("UPDATE tasks SET completed_pomodoros = completed_pomodoros + 1, focus_seconds = focus_seconds + ?, updated_at=? WHERE id=?",
                    [.int(seconds), .real(endedAt.timeIntervalSince1970), .int64(taskID)])
        }
        return PomodoroLog(id: sqlite3_last_insert_rowid(db), taskID: taskID, startedAt: startedAt, endedAt: endedAt, seconds: seconds)
    }

    public func stats(now: Date = Date(), calendar: Calendar = .current) throws -> FocusStats {
        var s = FocusStats()
        let dayStart = calendar.startOfDay(for: now)
        let weekStart = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)) ?? dayStart
        let today = try query("SELECT COUNT(*), COALESCE(SUM(seconds),0) FROM pomodoros WHERE ended_at >= ?", [.real(dayStart.timeIntervalSince1970)]) { st in
            (Int(sqlite3_column_int64(st, 0)), Int(sqlite3_column_int64(st, 1)))
        }.first ?? (0, 0)
        let week = try query("SELECT COUNT(*), COALESCE(SUM(seconds),0) FROM pomodoros WHERE ended_at >= ?", [.real(weekStart.timeIntervalSince1970)]) { st in
            (Int(sqlite3_column_int64(st, 0)), Int(sqlite3_column_int64(st, 1)))
        }.first ?? (0, 0)
        s.pomodorosToday = today.0; s.secondsToday = today.1
        s.pomodorosThisWeek = week.0; s.secondsThisWeek = week.1
        // Streak: walk back day by day while each day has a pomodoro (today may still be empty).
        let days = Set(try query("SELECT ended_at FROM pomodoros WHERE ended_at >= ?", [.real(now.addingTimeInterval(-400 * 86400).timeIntervalSince1970)]) { st in
            calendar.startOfDay(for: Date(timeIntervalSince1970: sqlite3_column_double(st, 0)))
        })
        var cursor = days.contains(dayStart) ? dayStart : calendar.date(byAdding: .day, value: -1, to: dayStart)!
        while days.contains(cursor) {
            s.streakDays += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor)!
        }
        return s
    }

    public func recentPomodoros(limit: Int = 50) throws -> [PomodoroLog] {
        try query("SELECT id, task_id, started_at, ended_at, seconds FROM pomodoros ORDER BY ended_at DESC LIMIT \(limit)", []) { st in
            PomodoroLog(id: sqlite3_column_int64(st, 0),
                        taskID: sqlite3_column_type(st, 1) == SQLITE_NULL ? nil : sqlite3_column_int64(st, 1),
                        startedAt: Date(timeIntervalSince1970: sqlite3_column_double(st, 2)),
                        endedAt: Date(timeIntervalSince1970: sqlite3_column_double(st, 3)),
                        seconds: Int(sqlite3_column_int64(st, 4)))
        }
    }

    // MARK: SQLite plumbing

    enum Bind { case text(String), int(Int), int64(Int64), real(Double), null }

    private func exec(_ sql: String) throws {
        var err: UnsafeMutablePointer<CChar>?
        guard sqlite3_exec(db, sql, nil, nil, &err) == SQLITE_OK else {
            let message = err.map { String(cString: $0) } ?? "unknown"
            sqlite3_free(err)
            throw StoreError.sql(message)
        }
    }

    private func prepare(_ sql: String, _ binds: [Bind]) throws -> OpaquePointer {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw StoreError.sql(String(cString: sqlite3_errmsg(db)))
        }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (i, b) in binds.enumerated() {
            let idx = Int32(i + 1)
            switch b {
            case .text(let s): sqlite3_bind_text(stmt, idx, s, -1, transient)
            case .int(let v): sqlite3_bind_int64(stmt, idx, Int64(v))
            case .int64(let v): sqlite3_bind_int64(stmt, idx, v)
            case .real(let v): sqlite3_bind_double(stmt, idx, v)
            case .null: sqlite3_bind_null(stmt, idx)
            }
        }
        return stmt
    }

    private func run(_ sql: String, _ binds: [Bind]) throws {
        let stmt = try prepare(sql, binds)
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_step(stmt) == SQLITE_DONE else { throw StoreError.sql(String(cString: sqlite3_errmsg(db))) }
    }

    private func query<T>(_ sql: String, _ binds: [Bind], map: (OpaquePointer) -> T) throws -> [T] {
        let stmt = try prepare(sql, binds)
        defer { sqlite3_finalize(stmt) }
        var out: [T] = []
        while sqlite3_step(stmt) == SQLITE_ROW { out.append(map(stmt)) }
        return out
    }

    private func scalarInt(_ sql: String) throws -> Int? {
        try query(sql, []) { Int(sqlite3_column_int64($0, 0)) }.first
    }

    static func text(_ s: OpaquePointer, _ i: Int32) -> String {
        guard let c = sqlite3_column_text(s, i) else { return "" }
        return String(cString: c)
    }

    private static func taskRow(_ s: OpaquePointer) -> PomoTask {
        let tags = text(s, 7).split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return PomoTask(id: sqlite3_column_int64(s, 0), title: text(s, 1), description: text(s, 2),
                        status: PomoTask.Status(rawValue: text(s, 3)) ?? .todo, priority: Int(sqlite3_column_int64(s, 4)),
                        dueDate: sqlite3_column_type(s, 5) == SQLITE_NULL ? nil : text(s, 5), project: text(s, 6), tags: tags,
                        estimatedPomodoros: Int(sqlite3_column_int64(s, 8)), completedPomodoros: Int(sqlite3_column_int64(s, 9)),
                        focusSeconds: Int(sqlite3_column_int64(s, 10)), addedBy: text(s, 11),
                        createdAt: Date(timeIntervalSince1970: sqlite3_column_double(s, 12)),
                        updatedAt: Date(timeIntervalSince1970: sqlite3_column_double(s, 13)),
                        completedAt: sqlite3_column_type(s, 14) == SQLITE_NULL ? nil : Date(timeIntervalSince1970: sqlite3_column_double(s, 14)),
                        sortOrder: Int(sqlite3_column_int64(s, 15)))
    }
}
