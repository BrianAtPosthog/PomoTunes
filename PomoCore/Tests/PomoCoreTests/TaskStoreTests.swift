import XCTest
@testable import PomoCore

final class TaskStoreTests: XCTestCase {
    func testAddListUpdateComplete() throws {
        let store = try TaskStore(path: ":memory:")
        let a = try store.add(PomoTask(title: "Write the sync layer", priority: 2, dueDate: PomoTask.dayString(Date()), tags: ["code"]))
        let b = try store.add(PomoTask(title: "Buy strings", priority: 4, addedBy: "claude"))
        XCTAssertEqual(try store.tasks(.open).map(\.title), ["Write the sync layer", "Buy strings"])
        XCTAssertEqual(try store.tasks(.today).map(\.id), [a.id])
        var edited = b
        edited.title = "Buy guitar strings"
        edited.status = .doing
        try store.update(edited)
        XCTAssertEqual(try store.tasks(.open).first?.title, "Buy guitar strings")   // 'doing' sorts first
        try store.complete(id: a.id, closingNote: "Shipped")
        XCTAssertEqual(try store.tasks(.done).map(\.id), [a.id])
        XCTAssertEqual(try store.notes(taskID: a.id).first?.body, "Shipped")
        XCTAssertEqual(try store.tasks(.all, search: "guitar").count, 1)
        try store.delete(id: b.id)
        XCTAssertEqual(try store.tasks(.all).count, 1)
    }

    func testPomodoroLogAndStats() throws {
        let store = try TaskStore(path: ":memory:")
        let t = try store.add(PomoTask(title: "Deep work", estimatedPomodoros: 3))
        let now = Date()
        try store.logPomodoro(taskID: t.id, startedAt: now.addingTimeInterval(-1500), endedAt: now)
        try store.logPomodoro(taskID: nil, startedAt: now.addingTimeInterval(-86400 - 1500), endedAt: now.addingTimeInterval(-86400))
        let task = try XCTUnwrap(try store.task(id: t.id))
        XCTAssertEqual(task.completedPomodoros, 1)
        XCTAssertEqual(task.focusSeconds, 1500)
        let stats = try store.stats(now: now)
        XCTAssertEqual(stats.pomodorosToday, 1)
        XCTAssertEqual(stats.secondsToday, 1500)
        XCTAssertEqual(stats.streakDays, 2)
        XCTAssertEqual(try store.recentPomodoros().count, 2)
    }

    func testPersistsToDisk() throws {
        let path = NSTemporaryDirectory() + "pomo-test-\(UUID().uuidString).sqlite"
        do {
            let store = try TaskStore(path: path)
            try store.add(PomoTask(title: "Persist me"))
        }
        let again = try TaskStore(path: path)
        XCTAssertEqual(try again.tasks().first?.title, "Persist me")
        try? FileManager.default.removeItem(atPath: path)
    }
}
