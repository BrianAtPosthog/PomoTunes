import Foundation

/// A task you can run pomodoros against. The schema is a subset of Brian's task-tracker
/// (title, description, status, priority, due date, project, tags, added_by) plus pomodoro counts.
public struct PomoTask: Identifiable, Codable, Hashable, Sendable {
    public enum Status: String, Codable, Sendable { case todo, doing, done }

    public var id: Int64
    public var title: String
    public var description: String
    public var status: Status
    /// 1 urgent … 4 low, same scale as the tracker.
    public var priority: Int
    /// "YYYY-MM-DD" or nil.
    public var dueDate: String?
    public var project: String
    public var tags: [String]
    public var estimatedPomodoros: Int
    public var completedPomodoros: Int
    public var focusSeconds: Int
    /// "me", "claude", "mcp", …
    public var addedBy: String
    public var createdAt: Date
    public var updatedAt: Date
    public var completedAt: Date?
    public var sortOrder: Int

    public init(id: Int64 = 0, title: String, description: String = "", status: Status = .todo, priority: Int = 3,
                dueDate: String? = nil, project: String = "", tags: [String] = [], estimatedPomodoros: Int = 1,
                completedPomodoros: Int = 0, focusSeconds: Int = 0, addedBy: String = "me",
                createdAt: Date = Date(), updatedAt: Date = Date(), completedAt: Date? = nil, sortOrder: Int = 0) {
        self.id = id; self.title = title; self.description = description; self.status = status; self.priority = priority
        self.dueDate = dueDate; self.project = project; self.tags = tags; self.estimatedPomodoros = estimatedPomodoros
        self.completedPomodoros = completedPomodoros; self.focusSeconds = focusSeconds; self.addedBy = addedBy
        self.createdAt = createdAt; self.updatedAt = updatedAt; self.completedAt = completedAt; self.sortOrder = sortOrder
    }

    public var isOpen: Bool { status != .done }

    public var isDueToday: Bool { dueDate == PomoTask.dayString(Date()) }
    public var isOverdue: Bool {
        guard let d = dueDate, isOpen else { return false }
        return d < PomoTask.dayString(Date())
    }

    public static func dayString(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .iso8601)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
}

public struct TaskNote: Identifiable, Codable, Hashable, Sendable {
    public var id: Int64
    public var taskID: Int64
    public var body: String
    public var addedBy: String
    public var createdAt: Date

    public init(id: Int64 = 0, taskID: Int64, body: String, addedBy: String = "me", createdAt: Date = Date()) {
        self.id = id; self.taskID = taskID; self.body = body; self.addedBy = addedBy; self.createdAt = createdAt
    }
}

/// One completed focus block.
public struct PomodoroLog: Identifiable, Codable, Hashable, Sendable {
    public var id: Int64
    public var taskID: Int64?
    public var startedAt: Date
    public var endedAt: Date
    public var seconds: Int

    public init(id: Int64 = 0, taskID: Int64?, startedAt: Date, endedAt: Date, seconds: Int) {
        self.id = id; self.taskID = taskID; self.startedAt = startedAt; self.endedAt = endedAt; self.seconds = seconds
    }
}

public struct FocusStats: Equatable, Sendable {
    public var pomodorosToday = 0
    public var secondsToday = 0
    public var pomodorosThisWeek = 0
    public var secondsThisWeek = 0
    /// Consecutive days (ending today or yesterday) with at least one pomodoro.
    public var streakDays = 0
    public init() {}
}
