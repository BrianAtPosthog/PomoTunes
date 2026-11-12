import XCTest
@testable import PomoCore

final class LinkParsingTests: XCTestCase {
    func testYouTubeLinksNormalizeToYouTubeMusic() {
        let pick = MusicPick.parse("https://www.youtube.com/watch?v=abc123")
        XCTAssertEqual(pick?.url.absoluteString, "https://music.youtube.com/watch?v=abc123")
        XCTAssertEqual(pick?.provider, .youtubeMusic)
        XCTAssertEqual(pick?.isSingleTrack, true)
        XCTAssertEqual(MusicPick.parse("youtu.be/xyz")?.url.absoluteString, "https://music.youtube.com/watch?v=xyz")
        XCTAssertEqual(MusicPick.parse("https://youtube.com/playlist?list=PL1")?.isSingleTrack, false)
    }

    func testSpotifyLinks() {
        let pick = MusicPick.parse("https://open.spotify.com/intl-de/playlist/37i9?si=xyz")
        XCTAssertEqual(pick?.url.absoluteString, "https://open.spotify.com/playlist/37i9")
        XCTAssertEqual(pick?.isSingleTrack, false)
    }

    func testAmbientAndJunk() {
        XCTAssertEqual(MusicPick.parse("pomotunes://ambient/brown")?.provider, .ambient)
        XCTAssertNil(MusicPick.parse("https://example.com/nope"))
        XCTAssertNil(MusicPick.parse(""))
    }
}

@MainActor
final class EngineTests: XCTestCase {
    /// Fresh defaults per test so saved settings don't leak between tests.
    private func makeEngine() -> PomodoroEngine {
        let suite = "PomoCoreTests-\(UUID().uuidString)"
        return PomodoroEngine(defaults: UserDefaults(suiteName: suite)!, configDefaults: UserDefaults(suiteName: suite + "-config")!)
    }

    func testFullSessionRunsFocusBreakFocusThenFinishes() {
        let engine = makeEngine()
        engine.config.pomodoroCount = 2
        engine.debugDurations = (focus: 10, breakTime: 5)
        var phases: [Phase] = []
        engine.onEnterPhase = { phases.append($0) }
        engine.start()
        XCTAssertEqual(engine.state.phase, .focus)
        XCTAssertEqual(engine.state.currentPomodoro, 1)
        engine.skip()
        XCTAssertEqual(engine.state.phase, .shortBreak)
        engine.skip()
        XCTAssertEqual(engine.state.phase, .focus)
        XCTAssertEqual(engine.state.currentPomodoro, 2)
        engine.skip()
        XCTAssertEqual(engine.state.phase, .finished)
        XCTAssertEqual(phases, [.focus, .shortBreak, .focus])
    }

    func testPauseKeepsRemaining() {
        let engine = makeEngine()
        engine.debugDurations = (focus: 60, breakTime: 5)
        engine.start()
        engine.pause()
        XCTAssertFalse(engine.state.isRunning)
        XCTAssertEqual(engine.state.remainingSeconds, 60)
        engine.resume()
        XCTAssertTrue(engine.state.isRunning)
        engine.reset()
        XCTAssertEqual(engine.state.phase, .idle)
    }

    func testCatchUpAdvancesThroughMissedPhases() {
        let engine = makeEngine()
        engine.config.pomodoroCount = 3
        engine.debugDurations = (focus: 10, breakTime: 5)
        engine.start()
        // Pretend 26 seconds passed while suspended: focus(10) + break(5) + focus(10) + 1s into break.
        engine.rewindForTesting(seconds: 26)
        engine.catchUp()
        XCTAssertEqual(engine.state.phase, .shortBreak)
        XCTAssertEqual(engine.state.currentPomodoro, 2)
        XCTAssertEqual(engine.remainingSeconds, 4)
        // And all the way past the end.
        engine.rewindForTesting(seconds: 1000)
        engine.catchUp()
        XCTAssertEqual(engine.state.phase, .finished)
    }

    func testUpcomingPhaseEnds() {
        let engine = makeEngine()
        engine.config.pomodoroCount = 2
        engine.debugDurations = (focus: 10, breakTime: 5)
        engine.start()
        let ends = engine.upcomingPhaseEnds()
        XCTAssertEqual(ends.map(\.phase), [.focus, .shortBreak, .focus])
        XCTAssertEqual(ends.map(\.pomodoro), [1, 1, 2])
        XCTAssertEqual(ends[2].date.timeIntervalSince(ends[0].date), 15, accuracy: 0.01)
    }

    func testLongBreakEveryTwo() {
        let engine = makeEngine()
        engine.config.pomodoroCount = 4
        engine.config.longBreakEvery = 2
        engine.config.longBreakMinutes = 15
        engine.start()
        engine.skip()                       // after pomodoro 1: short
        XCTAssertEqual(engine.state.phase, .shortBreak)
        engine.skip(); engine.skip()        // after pomodoro 2: long
        XCTAssertEqual(engine.state.phase, .longBreak)
        XCTAssertEqual(engine.state.phaseDuration, 15 * 60)
        engine.skip(); engine.skip()        // after pomodoro 3: short
        XCTAssertEqual(engine.state.phase, .shortBreak)
        engine.skip(); engine.skip()        // after pomodoro 4: finished (no trailing break)
        XCTAssertEqual(engine.state.phase, .finished)
        XCTAssertEqual(engine.config.totalMinutes, 25 * 4 + 5 + 15 + 5)
    }

    func testCountdownTicksFireOncePerSecondInTheLastTen() {
        let engine = makeEngine()
        engine.debugDurations = (focus: 30, breakTime: 5)
        var ticks: [Int] = []
        engine.onCountdownTick = { ticks.append($0) }
        engine.start()
        engine.rewindForTesting(seconds: 22)   // 8 s left
        engine.tickForTesting()
        engine.tickForTesting()                // same second again: no duplicate
        XCTAssertEqual(ticks, [8])
        engine.rewindForTesting(seconds: 1)    // 7 s left
        engine.tickForTesting()
        XCTAssertEqual(ticks, [8, 7])
    }

    func testFocusCompletionIsLoggedWithTheTask() {
        let engine = makeEngine()
        engine.config.pomodoroCount = 2
        engine.debugDurations = (focus: 10, breakTime: 5)
        var logged: [(Int, Int64?)] = []
        engine.onFocusCompleted = { start, end, task in logged.append((Int(end.timeIntervalSince(start).rounded()), task)) }
        engine.start(taskID: 7, taskTitle: "Write tests")
        XCTAssertEqual(engine.state.taskTitle, "Write tests")
        engine.rewindForTesting(seconds: 10)
        engine.catchUp()                       // focus 1 completes naturally
        XCTAssertEqual(logged.count, 1)
        XCTAssertEqual(logged[0].0, 10)
        XCTAssertEqual(logged[0].1, 7)
        engine.skip()                          // break -> focus 2
        engine.skip()                          // focus 2 skipped: not logged
        XCTAssertEqual(engine.state.phase, .finished)
        XCTAssertEqual(logged.count, 1)
    }

    func testClockFormat() {
        XCTAssertEqual(formatClock(65), "01:05")
        XCTAssertEqual(formatClock(3600), "1:00:00")
    }
}
