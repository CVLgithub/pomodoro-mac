import Foundation

/// 100% fictional German demo data for Demo Mode and automated CI screenshots.
public enum DemoData {
    public static func populate(into db: SQLiteDatabase, now: Date = Date()) throws {
        let todayKey = PomodoroDate.formatDateKey(now)
        let yesterdayKey = PomodoroDate.addDays(toDateKey: todayKey, days: -1)
        let tomorrowKey = PomodoroDate.addDays(toDateKey: todayKey, days: 1)
        let in3DaysKey = PomodoroDate.addDays(toDateKey: todayKey, days: 3)
        let nowISO = PomodoroDate.toLocalISOString(now)

        // Tag Groups (Projects)
        let gStudium = TagGroup(id: "demo-group-studium", name: "Studium", createdAt: nowISO, updatedAt: nowISO)
        let gProjekt = TagGroup(id: "demo-group-projekt", name: "Nebenprojekte", createdAt: nowISO, updatedAt: nowISO)
        try db.saveTagGroup(gStudium)
        try db.saveTagGroup(gProjekt)

        // Tags
        let tMathe = Tag(id: "demo-tag-mathe", name: "Analysis II", color: "#4F46E5", groupId: gStudium.id, createdAt: nowISO, updatedAt: nowISO)
        let tInfo = Tag(id: "demo-tag-info", name: "Algorithmen", color: "#0EA5E9", groupId: gStudium.id, createdAt: nowISO, updatedAt: nowISO)
        let tPhysik = Tag(id: "demo-tag-physik", name: "Experimentalphysik", color: "#10B981", groupId: gStudium.id, createdAt: nowISO, updatedAt: nowISO)
        let tApp = Tag(id: "demo-tag-app", name: "Mac-App", color: "#F97316", groupId: gProjekt.id, createdAt: nowISO, updatedAt: nowISO)
        let tLesen = Tag(id: "demo-tag-lesen", name: "Fachliteratur", color: "#A855F7", groupId: PomodoroConstants.generalTagGroupID, createdAt: nowISO, updatedAt: nowISO)
        for tag in [tMathe, tInfo, tPhysik, tApp, tLesen] {
            try db.saveTag(tag)
        }

        // Tasks (overdue, today, upcoming, recurring, no date, completed)
        let tasks: [PomodoroTask] = [
            PomodoroTask(id: "demo-task-1", title: "Übungsblatt 6 – Reihenkonvergenz", date: todayKey, tagId: tMathe.id, createdAt: nowISO, updatedAt: nowISO),
            PomodoroTask(id: "demo-task-2", title: "Graphen-Traversal implementieren", date: todayKey, tagId: tInfo.id, createdAt: nowISO, updatedAt: nowISO),
            PomodoroTask(id: "demo-task-3", title: "Laborprotokoll Optik gegenlesen", date: yesterdayKey, tagId: tPhysik.id, createdAt: nowISO, updatedAt: nowISO),
            PomodoroTask(id: "demo-task-4", title: "Menüleisten-Popover testen", date: todayKey, tagId: tApp.id, createdAt: nowISO, updatedAt: nowISO),
            PomodoroTask(id: "demo-task-5", title: "Präsentationsfolien fertigstellen", date: tomorrowKey, tagId: tInfo.id, createdAt: nowISO, updatedAt: nowISO),
            PomodoroTask(id: "demo-task-6", title: "Altklausur 2024 durchrechnen", date: in3DaysKey, tagId: tMathe.id, createdAt: nowISO, updatedAt: nowISO),
            PomodoroTask(id: "demo-task-7", title: "Karteikarten wiederholen", date: PomodoroDate.addDays(toDateKey: todayKey, days: -7), tagId: tLesen.id, recurrenceType: .weekly, recurrenceDays: [1, 3, 5], createdAt: nowISO, updatedAt: nowISO),
            PomodoroTask(id: "demo-task-8", title: "Literaturliste für Seminar sortieren", date: nil, tagId: tLesen.id, createdAt: nowISO, updatedAt: nowISO),
            PomodoroTask(id: "demo-task-9", title: "Skript Kapitel 3 zusammenfassen", date: todayKey, tagId: tMathe.id, isCompleted: true, completedAt: nowISO, createdAt: nowISO, updatedAt: nowISO)
        ]
        for task in tasks {
            try db.saveTask(task)
        }

        // Realistic fictional focus sessions over the past 10 days (creates a nice 6-day streak & full charts!)
        let sessionSpecs: [(daysAgo: Int, startHour: Int, minutes: Int, title: String, taskId: String?, tagId: String)] = [
            (0, 9, 50, "Übungsblatt 6 – Reihenkonvergenz", "demo-task-1", tMathe.id),
            (0, 10, 25, "Graphen-Traversal implementieren", "demo-task-2", tInfo.id),
            (0, 14, 30, "Menüleisten-Popover testen", "demo-task-4", tApp.id),
            (1, 9, 45, "Analysis Vorlesungsnachbereitung", nil, tMathe.id),
            (1, 11, 50, "Dynamische Programmierung", nil, tInfo.id),
            (1, 15, 35, "Laborprotokoll Optik", "demo-task-3", tPhysik.id),
            (2, 10, 60, "Skript Kapitel 3 zusammenfassen", "demo-task-9", tMathe.id),
            (2, 14, 40, "Mac-App Feinschliff", nil, tApp.id),
            (3, 9, 50, "Algorithmen Übung", nil, tInfo.id),
            (3, 13, 25, "Fachliteratur lesen", nil, tLesen.id),
            (4, 10, 45, "Experimentalphysik Aufgaben", nil, tPhysik.id),
            (4, 16, 30, "Analysis Tutorium", nil, tMathe.id),
            (5, 11, 55, "Graphen-Algorithmen", nil, tInfo.id),
            (7, 10, 40, "Wochenplanung & Lesen", nil, tLesen.id),
            (8, 14, 65, "Analysis Übungsblatt 5", nil, tMathe.id),
            (9, 9, 35, "Nebenprojekt Architektur", nil, tApp.id)
        ]

        let cal = PomodoroDate.calendar
        for (idx, spec) in sessionSpecs.enumerated() {
            let dayDate = PomodoroDate.addDays(to: now, days: -spec.daysAgo)
            let dayKey = PomodoroDate.formatDateKey(dayDate)
            var comps = cal.dateComponents([.year, .month, .day], from: dayDate)
            comps.hour = spec.startHour
            comps.minute = 0
            comps.second = 0
            let start = cal.date(from: comps) ?? dayDate
            let end = start.addingTimeInterval(Double(spec.minutes) * 60)
            let startISO = PomodoroDate.toLocalISOString(start)
            let endISO = PomodoroDate.toLocalISOString(end)
            let session = Session(
                id: String(format: "demo-session-%02d", idx + 1),
                title: spec.title,
                date: dayKey,
                startTime: startISO,
                endTime: endISO,
                durationMinutes: spec.minutes,
                taskId: spec.taskId,
                tagId: spec.tagId,
                syncStatus: .synced,
                createdAt: endISO,
                updatedAt: endISO
            )
            try db.saveSession(session)
        }

        // Default demo timer state: Focus mode ready on first today task, 1 focus completed in cycle
        var timer = TimerEngine.createDefaultState(now: now)
        timer.selectedTaskId = "demo-task-1"
        timer.selectedTagId = tMathe.id
        timer.completedFocusCountInCycle = 1
        try db.saveTimerState(timer)

        // Demo settings with 3h daily goal so goal bars & menu bar showcase nicely
        var settings = try db.loadSettings()
        settings.notifications.dailyFocusGoalHours = 3.0
        settings.menuBarDisplayMode = .withContext
        settings.dockBadgeMode = .remainingTime
        try db.saveSettings(settings)
    }
}
