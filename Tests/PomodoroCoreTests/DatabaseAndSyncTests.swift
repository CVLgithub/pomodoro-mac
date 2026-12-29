import XCTest
@testable import PomodoroCore

private final class MockTransport: HTTPTransport {
    var handler: ((URLRequest) -> Result<(statusCode: Int, data: Data), Error>)?
    var requests: [URLRequest] = []

    func send(_ request: URLRequest, completion: @escaping (Result<(statusCode: Int, data: Data), Error>) -> Void) {
        requests.append(request)
        if let handler = handler {
            completion(handler(request))
        } else {
            completion(.success((200, Data("{}".utf8))))
        }
    }
}

final class DatabaseAndSyncTests: XCTestCase {
    func testSQLiteCRUDReassignmentAndDownsync() throws {
        let db = try SQLiteDatabase(inMemory: true)
        let now = PomodoroDate.parseISO("2026-12-20T12:00:00+01:00")!
        let iso = PomodoroDate.toLocalISOString(now)

        // Default Allgemein tag & group exist
        XCTAssertEqual(try db.listTags().first?.id, PomodoroConstants.generalTagID)
        XCTAssertThrowsError(try db.deleteTag(id: PomodoroConstants.generalTagID))

        let tag = Tag(id: "tag-1", name: "Mathe", color: "#4F46E5", createdAt: iso, updatedAt: iso)
        try db.saveTag(tag)
        let task = PomodoroTask(id: "task-1", title: "Blatt 1", date: "2026-12-20", tagId: tag.id, createdAt: iso, updatedAt: iso)
        try db.saveTask(task)
        let session = Session(id: "sess-1", title: "Blatt 1", date: "2026-12-20", startTime: iso, endTime: iso, durationMinutes: 25, taskId: task.id, tagId: tag.id, createdAt: iso, updatedAt: iso)
        try db.saveSession(session)

        // Deleting tag reassigns task & session to Allgemein
        let delTag = try db.deleteTag(id: tag.id, now: now)
        XCTAssertEqual(delTag.reassignedTaskIds, ["task-1"])
        XCTAssertEqual(delTag.reassignedSessionIds, ["sess-1"])
        XCTAssertEqual(try db.listTasks().first?.tagId, PomodoroConstants.generalTagID)
        XCTAssertEqual(try db.listSessions().first?.tagId, PomodoroConstants.generalTagID)

        // Downsync merge honors updatedAt and normalizes Allgemein
        let newerISO = "2026-12-20T13:00:00+01:00"
        let response = EntriesResponse(
            tagGroups: [EntriesTagGroup(id: "grp-2", name: "Uni", isCompleted: false, completedAt: nil, createdAt: newerISO, updatedAt: newerISO, isDeleted: false, deletedAt: nil)],
            tags: [EntriesTag(id: "tag-remote", name: "Physik", color: "#10B981", groupId: "grp-2", isCompleted: false, completedAt: nil, createdAt: newerISO, updatedAt: newerISO, isDeleted: false, deletedAt: nil)],
            tasks: [EntriesTask(id: "task-1", title: "Blatt 1 (neu)", date: "2026-12-20", tagId: "tag-remote", isCompleted: false, recurrenceType: "none", recurrenceDays: [], createdAt: iso, updatedAt: newerISO, isDeleted: false, deletedAt: nil)],
            sessions: []
        )
        try db.applyDownsyncEntries(response, now: now)
        XCTAssertEqual(try db.listTasks().first?.title, "Blatt 1 (neu)")
        XCTAssertEqual(try db.listTasks().first?.tagId, "tag-remote")
    }

    func testMenuBarPresenterModesAndDockBadge() {
        let t0 = PomodoroDate.parseISO("2026-12-20T10:00:00+01:00")!
        let idle = TimerEngine.createDefaultState(now: t0)
        let running = TimerEngine.start(idle, now: t0)
        let t1 = t0.addingTimeInterval(300) // 20:00 remaining

        let withCtx = MenuBarPresenter.build(
            timer: running,
            stopwatch: StopwatchStateRecord(),
            todayFocusMinutes: 75,
            dailyGoalHours: 3.0,
            displayMode: .withContext,
            dockBadgeMode: .remainingTime,
            timerTaskTitle: "Übungsblatt 6 – Reihenkonvergenz",
            timerTagName: "Analysis II",
            stopwatchTaskTitle: nil,
            stopwatchTagName: nil,
            now: t1
        )
        XCTAssertTrue(withCtx.statusTitle.hasPrefix(" 20:00 · "))
        XCTAssertEqual(withCtx.dockBadge, "20:00")
        XCTAssertTrue(withCtx.isActive)
        if case .focusRing(let p) = withCtx.iconKind {
            XCTAssertEqual(p, 0.2, accuracy: 0.01)
        } else {
            XCTFail("Expected focusRing")
        }

        let goalIdle = MenuBarPresenter.build(
            timer: idle,
            stopwatch: StopwatchStateRecord(),
            todayFocusMinutes: 90,
            dailyGoalHours: 3.0,
            displayMode: .withDailyGoal,
            dockBadgeMode: .todayFocus,
            timerTaskTitle: nil,
            timerTagName: nil,
            stopwatchTaskTitle: nil,
            stopwatchTagName: nil,
            now: t1
        )
        XCTAssertEqual(goalIdle.statusTitle, " 1:30/3:00")
        XCTAssertEqual(goalIdle.dockBadge, "1:30")
        XCTAssertEqual(goalIdle.iconKind, .idle)
        XCTAssertFalse(goalIdle.isActive)
    }

    func testLiveTimerSyncPullAndRemoteOwnership() throws {
        let transport = MockTransport()
        let api = PomodoroAPIClient(transport: transport)
        let coordinator = LiveTimerSyncCoordinator(api: api, deviceId: "mac-1")

        let remoteTimer = SharedTimerState(from: TimerEngine.start(TimerEngine.createDefaultState()))
        let snapshot = LiveTimerSnapshot(
            revision: 5,
            deviceId: "iphone-1",
            updatedAt: PomodoroDate.toLocalISOString(),
            state: SharedLiveState(timer: remoteTimer, stopwatch: SharedStopwatchState(from: StopwatchStateRecord()), timerWriterDeviceId: "iphone-1")
        )
        let encoded = try JSONEncoder().encode(snapshot)
        transport.handler = { _ in .success((200, encoded)) }

        let appliedExpectation = expectation(description: "apply remote timer")
        coordinator.getConfig = { (true, "http://localhost:3000", "11111111-1111-4111-8111-111111111111") }
        coordinator.getLocalStates = { (TimerEngine.createDefaultState(), StopwatchStateRecord()) }
        coordinator.applyRemoteStates = { timer, _ in
            if timer?.status == .running {
                appliedExpectation.fulfill()
            }
        }

        coordinator.pull()
        waitForExpectations(timeout: 2.0)
        XCTAssertEqual(coordinator.currentRevision, 5)
        XCTAssertTrue(coordinator.isRemoteOwned)
    }

    func testDemoDataPopulatesCleanly() throws {
        let db = try SQLiteDatabase(inMemory: true)
        try DemoData.populate(into: db)
        XCTAssertGreaterThanOrEqual(try db.listTags().count, 5)
        XCTAssertGreaterThanOrEqual(try db.listTasks().count, 8)
        XCTAssertGreaterThanOrEqual(try db.listSessions().count, 10)
    }

    func testUserIdValidation() {
        XCTAssertEqual(
            try? PomodoroDate.validateAndNormalizeUserId("  11111111-2222-4333-8444-555555555555 "),
            "11111111-2222-4333-8444-555555555555"
        )
        XCTAssertThrowsError(try PomodoroDate.validateAndNormalizeUserId("not-a-uuid"))
    }
}
