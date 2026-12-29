import XCTest
@testable import PomodoroCore

final class TaskAndStatsTests: XCTestCase {
    func testTaskRecurrenceAndGrouping() {
        let iso = "2026-12-20T09:00:00+01:00"
        let tasks = [
            PomodoroTask(id: "t1", title: "Überfällig", date: "2026-12-18", createdAt: iso, updatedAt: iso),
            PomodoroTask(id: "t2", title: "Heute", date: "2026-12-20", createdAt: iso, updatedAt: iso),
            PomodoroTask(id: "t3", title: "Morgen", date: "2026-12-21", createdAt: iso, updatedAt: iso),
            PomodoroTask(id: "t4", title: "Wöchentlich", date: "2026-12-14", recurrenceType: .weekly, recurrenceDays: [1, 3, 5], createdAt: iso, updatedAt: iso),
            PomodoroTask(id: "t5", title: "Ohne Datum", date: nil, createdAt: iso, updatedAt: iso),
            PomodoroTask(id: "t6", title: "Erledigt", date: "2026-12-20", isCompleted: true, completedAt: iso, createdAt: iso, updatedAt: iso)
        ]

        let sections = TaskRecurrence.groupTasks(tasks, todayKey: "2026-12-20")
        XCTAssertEqual(sections.map { $0.kind }, [.overdue, .today, .upcoming, .recurring, .noDate, .completed])

        // 2026-12-21 is Monday (weekday 1)
        let mondayOccs = TaskRecurrence.resolvedOccurrences(tasks: tasks, for: "2026-12-21", lookup: [:])
        XCTAssertEqual(Set(mondayOccs.map { $0.task.id }), Set(["t3", "t4"]))
        XCTAssertEqual(TaskRecurrence.formatDays([5, 0, 1]), "Mo, Fr, So")
    }

    func testStatsStreakBarsAndComparison() {
        let todayKey = "2026-12-23" // Wednesday
        let anchor = PomodoroDate.parseDateKey(todayKey)!
        let sessions = [
            Session(id: "s1", title: "A", date: "2026-12-23", startTime: "2026-12-23T09:00:00+01:00", endTime: "2026-12-23T10:00:00+01:00", durationMinutes: 60, tagId: "tagA", createdAt: "", updatedAt: ""),
            Session(id: "s2", title: "B", date: "2026-12-22", startTime: "2026-12-22T09:00:00+01:00", endTime: "2026-12-22T09:30:00+01:00", durationMinutes: 30, tagId: "tagB", createdAt: "", updatedAt: ""),
            Session(id: "s3", title: "C", date: "2026-12-21", startTime: "2026-12-21T09:00:00+01:00", endTime: "2026-12-21T09:30:00+01:00", durationMinutes: 30, tagId: "tagA", createdAt: "", updatedAt: ""),
            // Previous week Mon..Wed (Dec 14..16) = 60 min total
            Session(id: "s4", title: "D", date: "2026-12-14", startTime: "2026-12-14T09:00:00+01:00", endTime: "2026-12-14T10:00:00+01:00", durationMinutes: 60, tagId: "tagA", createdAt: "", updatedAt: ""),
            // Previous week Friday (Dec 18) should be excluded when comparing running week Mon..Wed
            Session(id: "s5", title: "E", date: "2026-12-18", startTime: "2026-12-18T09:00:00+01:00", endTime: "2026-12-18T11:00:00+01:00", durationMinutes: 120, tagId: "tagA", createdAt: "", updatedAt: "")
        ]

        XCTAssertEqual(StatsCalculator.computeFocusStreak(sessions: sessions, todayKey: todayKey), 3)

        let weekRange = StatsCalculator.range(for: .week, anchor: anchor)
        let weekSessions = StatsCalculator.filterSessions(sessions, in: weekRange)
        let summary = StatsCalculator.summarize(weekSessions)
        XCTAssertEqual(summary.totalMinutes, 120)
        XCTAssertEqual(summary.activeDays, 3)
        XCTAssertEqual(summary.averageMinutesPerActiveDay, 40)
        XCTAssertEqual(summary.tags.first?.tagId, "tagA")

        let bars = StatsCalculator.buildBars(period: .week, anchor: anchor, sessions: sessions, todayKey: todayKey)
        XCTAssertEqual(bars.count, 7)
        XCTAssertEqual(bars[2].minutes, 60)
        XCTAssertTrue(bars[2].isCurrent)

        let cmp = StatsCalculator.comparePreviousPeriod(
            period: .week,
            anchor: anchor,
            sessions: sessions,
            currentMinutes: summary.totalMinutes,
            todayKey: todayKey
        )
        XCTAssertEqual(cmp?.previousMinutes, 60)
        XCTAssertEqual(cmp?.changePercent, 100)
        XCTAssertEqual(cmp.flatMap(StatsCalculator.formatPeriodComparison), "+100 % ggü. Vorwoche")
    }

    func testSessionInputValidation() {
        let now = PomodoroDate.parseISO("2026-12-20T18:00:00+01:00")!
        let valid = SessionInputValidator.validateManualSession(
            ManualSessionDraft(title: "Lernen", date: "2026-12-20", startTime: "14:00", endTime: "15:00"),
            now: now
        )
        if case .failure(let err) = valid { XCTFail("Expected success, got \(err)") }

        let future = SessionInputValidator.validateManualSession(
            ManualSessionDraft(title: "Zukunft", date: "2026-12-20", startTime: "17:30", endTime: "19:00"),
            now: now
        )
        if case .success = future { XCTFail("Expected failure for future session") }

        let base = Session(
            id: "s1",
            title: "Alt",
            date: "2026-12-20",
            startTime: "2026-12-20T10:00:00+01:00",
            endTime: "2026-12-20T11:00:00+01:00",
            durationMinutes: 50,
            createdAt: "",
            updatedAt: ""
        )
        let mismatch = SessionInputValidator.validateEdit(
            session: base,
            draft: SessionEditDraft(title: "Neu", date: "2026-12-20", startTime: "10:00", endTime: "11:00", focusMinutes: "40", pauseMinutes: "10"),
            now: now
        )
        if case .success = mismatch { XCTFail("Expected sum validation error") }

        let goodEdit = SessionInputValidator.validateEdit(
            session: base,
            draft: SessionEditDraft(title: "Neu", date: "2026-12-20", startTime: "10:00", endTime: "11:00", focusMinutes: "45", pauseMinutes: "15"),
            now: now
        )
        switch goodEdit {
        case .success(let res):
            XCTAssertEqual(res.title, "Neu")
            XCTAssertEqual(res.durationMinutes, 45)
        case .failure(let err):
            XCTFail("Unexpected error: \(err)")
        }
    }
}
