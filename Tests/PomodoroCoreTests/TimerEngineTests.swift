import XCTest
@testable import PomodoroCore

final class TimerEngineTests: XCTestCase {
    func testStartPauseResumeExtendAndCompleteCycle() {
        let t0 = PomodoroDate.parseISO("2026-12-20T10:00:00+01:00")!
        var state = TimerEngine.createDefaultState(now: t0)
        XCTAssertEqual(TimerEngine.remainingSeconds(for: state, now: t0), 25 * 60)
        XCTAssertEqual(TimerEngine.cycleRound(mode: state.activeMode, completedFocusCountInCycle: state.completedFocusCountInCycle), 1)

        state = TimerEngine.start(state, now: t0)
        XCTAssertEqual(state.status, .running)

        let t1 = t0.addingTimeInterval(600) // 10 min elapsed
        XCTAssertEqual(TimerEngine.remainingSeconds(for: state, now: t1), 15 * 60)
        XCTAssertEqual(TimerEngine.elapsedSeconds(for: state, now: t1), 600)
        XCTAssertEqual(TimerEngine.progress(for: state, now: t1), 10.0 / 25.0, accuracy: 0.001)

        // Extend by +5 min while running
        state = TimerEngine.extend(state, seconds: 300, now: t1)
        XCTAssertEqual(state.extraSeconds, 300)
        XCTAssertEqual(TimerEngine.remainingSeconds(for: state, now: t1), 20 * 60)

        // Pause & resume
        state = TimerEngine.pause(state, now: t1)
        XCTAssertEqual(state.status, .paused)
        XCTAssertEqual(state.pausedRemainingSeconds, 20 * 60)

        let t2 = t1.addingTimeInterval(120)
        state = TimerEngine.resume(state, now: t2)
        XCTAssertEqual(state.status, .running)
        XCTAssertEqual(TimerEngine.remainingSeconds(for: state, now: t2), 20 * 60)

        // Expire at t2 + 20m
        let tEnd = t2.addingTimeInterval(20 * 60)
        XCTAssertTrue(TimerEngine.isExpired(state, now: tEnd))
        let session = TimerEngine.buildFocusSession(from: state, task: nil, endedAt: tEnd)
        XCTAssertNotNil(session)
        XCTAssertEqual(session?.durationMinutes, 30)

        // Complete -> shortBreak (round 1 done)
        let completion1 = TimerEngine.complete(state, autoSwitchToBreaks: true, completedAt: tEnd)
        XCTAssertEqual(completion1.completedMode, .focus)
        XCTAssertEqual(completion1.nextState.activeMode, .shortBreak)
        XCTAssertEqual(completion1.nextState.completedFocusCountInCycle, 1)

        // 4th focus completion -> longBreak
        var fourth = state
        fourth.completedFocusCountInCycle = 3
        let completion4 = TimerEngine.complete(fourth, autoSwitchToBreaks: true, completedAt: tEnd)
        XCTAssertEqual(completion4.nextState.activeMode, .longBreak)
        XCTAssertEqual(completion4.nextState.completedFocusCountInCycle, 0)
        XCTAssertEqual(TimerEngine.cycleRound(mode: .longBreak, completedFocusCountInCycle: 0), 4)

        // autoSwitchToBreaks = false stays in focus
        let stayFocus = TimerEngine.complete(fourth, autoSwitchToBreaks: false, completedAt: tEnd)
        XCTAssertEqual(stayFocus.nextState.activeMode, .focus)
    }

    func testStepDurationMinutes() {
        XCTAssertEqual(TimerEngine.stepDurationMinutes(current: 5, direction: 1), 6)
        XCTAssertEqual(TimerEngine.stepDurationMinutes(current: 9, direction: 1), 10)
        XCTAssertEqual(TimerEngine.stepDurationMinutes(current: 10, direction: 1), 15)
        XCTAssertEqual(TimerEngine.stepDurationMinutes(current: 12, direction: 1), 15)
        XCTAssertEqual(TimerEngine.stepDurationMinutes(current: 12, direction: -1), 10)
        XCTAssertEqual(TimerEngine.stepDurationMinutes(current: 10, direction: -1), 9)
        XCTAssertEqual(TimerEngine.stepDurationMinutes(current: 1, direction: -1), 1)
        XCTAssertEqual(TimerEngine.stepDurationMinutes(current: 180, direction: 1), 180)
    }

    func testStopwatchPhasesAndMinimumThreshold() {
        let t0 = PomodoroDate.parseISO("2026-12-20T10:00:00+01:00")!
        var sw = StopwatchStateRecord()
        sw = StopwatchEngine.start(sw, now: t0)
        XCTAssertEqual(sw.status, .running)
        XCTAssertEqual(sw.phase, .active)

        // Stopping after 15 seconds saves nothing
        let shortStop = StopwatchEngine.stop(sw, task: nil, now: t0.addingTimeInterval(15))
        XCTAssertNil(shortStop.session)
        XCTAssertEqual(shortStop.nextState.status, .idle)

        // Active 4 minutes -> break 2 minutes -> active 3 minutes => 7 min recorded
        let t1 = t0.addingTimeInterval(240)
        sw = StopwatchEngine.switchPhase(sw, now: t1)
        XCTAssertEqual(sw.phase, .break)
        XCTAssertEqual(sw.activeElapsedSeconds, 240)

        let t2 = t1.addingTimeInterval(120)
        sw = StopwatchEngine.switchPhase(sw, now: t2)
        XCTAssertEqual(sw.phase, .active)
        XCTAssertEqual(sw.breakElapsedSeconds, 120)

        let t3 = t2.addingTimeInterval(180)
        let result = StopwatchEngine.stop(sw, task: nil, now: t3)
        XCTAssertEqual(result.nextState.status, .idle)
        XCTAssertEqual(result.session?.durationMinutes, 7)
    }
}
