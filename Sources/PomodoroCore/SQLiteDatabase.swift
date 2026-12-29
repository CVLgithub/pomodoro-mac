import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public struct DeleteTagResult: Equatable {
    public let reassignedTaskIds: [String]
    public let reassignedSessionIds: [String]

    public init(reassignedTaskIds: [String], reassignedSessionIds: [String]) {
        self.reassignedTaskIds = reassignedTaskIds
        self.reassignedSessionIds = reassignedSessionIds
    }
}

public struct DeleteTaskResult: Equatable {
    public let affectedSessionIds: [String]

    public init(affectedSessionIds: [String]) {
        self.affectedSessionIds = affectedSessionIds
    }
}

/// Thread-safe local-first SQLite database with full schema parity to the Pomodoro mobile app.
public final class SQLiteDatabase {
    private var db: OpaquePointer?
    private let queue = DispatchQueue(label: "de.cvl.pomodoro-mac.sqlite")

    public init(path: String) throws {
        var pointer: OpaquePointer?
        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(path, &pointer, flags, nil) == SQLITE_OK, let opened = pointer else {
            let msg = pointer.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "SQLite konnte nicht geöffnet werden."
            sqlite3_close(pointer)
            throw NSError(domain: "PomodoroSQLite", code: 1, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        self.db = opened
        try initializeSchema()
    }

    public convenience init(inMemory: Bool = true) throws {
        try self.init(path: inMemory ? ":memory:" : SQLiteDatabase.defaultDatabasePath())
    }

    deinit {
        if let db = db {
            sqlite3_close(db)
        }
    }

    public static func defaultDatabasePath() -> String {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        let folder = appSupport.appendingPathComponent("PomodoroMac", isDirectory: true)
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("pomodoro.db").path
    }

    // MARK: - Low-Level Helpers

    private func exec(_ sql: String) throws {
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errMsg) != SQLITE_OK {
            let msg = errMsg.map { String(cString: $0) } ?? "SQLite-Fehler"
            sqlite3_free(errMsg)
            throw NSError(domain: "PomodoroSQLite", code: 2, userInfo: [NSLocalizedDescriptionKey: msg])
        }
    }

    private enum BindValue {
        case text(String?)
        case int(Int?)
    }

    private func bind(_ stmt: OpaquePointer?, values: [BindValue]) {
        for (idx, val) in values.enumerated() {
            let pos = Int32(idx + 1)
            switch val {
            case .text(let s):
                if let s = s {
                    sqlite3_bind_text(stmt, pos, s, -1, SQLITE_TRANSIENT)
                } else {
                    sqlite3_bind_null(stmt, pos)
                }
            case .int(let n):
                if let n = n {
                    sqlite3_bind_int64(stmt, pos, Int64(n))
                } else {
                    sqlite3_bind_null(stmt, pos)
                }
            }
        }
    }

    private func run(_ sql: String, values: [BindValue] = []) throws {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            let msg = String(cString: sqlite3_errmsg(db))
            throw NSError(domain: "PomodoroSQLite", code: 3, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        defer { sqlite3_finalize(stmt) }
        bind(stmt, values: values)
        let rc = sqlite3_step(stmt)
        if rc != SQLITE_DONE && rc != SQLITE_ROW {
            let msg = String(cString: sqlite3_errmsg(db))
            throw NSError(domain: "PomodoroSQLite", code: 4, userInfo: [NSLocalizedDescriptionKey: msg])
        }
    }

    private func query<T>(_ sql: String, values: [BindValue] = [], map: (OpaquePointer) -> T) throws -> [T] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let prepared = stmt else {
            let msg = String(cString: sqlite3_errmsg(db))
            throw NSError(domain: "PomodoroSQLite", code: 5, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        defer { sqlite3_finalize(prepared) }
        bind(prepared, values: values)
        var rows: [T] = []
        while true {
            let rc = sqlite3_step(prepared)
            if rc == SQLITE_ROW {
                rows.append(map(prepared))
            } else if rc == SQLITE_DONE {
                break
            } else {
                let msg = String(cString: sqlite3_errmsg(db))
                throw NSError(domain: "PomodoroSQLite", code: 6, userInfo: [NSLocalizedDescriptionKey: msg])
            }
        }
        return rows
    }

    private func columnText(_ stmt: OpaquePointer, _ idx: Int32) -> String? {
        guard sqlite3_column_type(stmt, idx) != SQLITE_NULL,
              let ptr = sqlite3_column_text(stmt, idx) else { return nil }
        return String(cString: ptr)
    }

    private func columnInt(_ stmt: OpaquePointer, _ idx: Int32) -> Int? {
        guard sqlite3_column_type(stmt, idx) != SQLITE_NULL else { return nil }
        return Int(sqlite3_column_int64(stmt, idx))
    }

    private func initializeSchema() throws {
        try queue.sync {
            let now = PomodoroDate.toLocalISOString()
            try exec("PRAGMA foreign_keys = ON;")
            try exec("""
                CREATE TABLE IF NOT EXISTS tag_groups (
                    id TEXT PRIMARY KEY NOT NULL,
                    name TEXT NOT NULL,
                    isCompleted INTEGER NOT NULL DEFAULT 0,
                    completedAt TEXT,
                    createdAt TEXT NOT NULL,
                    updatedAt TEXT NOT NULL,
                    isDeleted INTEGER NOT NULL DEFAULT 0,
                    deletedAt TEXT
                );
                CREATE TABLE IF NOT EXISTS tags (
                    id TEXT PRIMARY KEY NOT NULL,
                    name TEXT NOT NULL COLLATE NOCASE,
                    color TEXT NOT NULL,
                    groupId TEXT,
                    isCompleted INTEGER NOT NULL DEFAULT 0,
                    completedAt TEXT,
                    createdAt TEXT NOT NULL,
                    updatedAt TEXT NOT NULL,
                    isDeleted INTEGER NOT NULL DEFAULT 0,
                    deletedAt TEXT
                );
                CREATE TABLE IF NOT EXISTS tasks (
                    id TEXT PRIMARY KEY NOT NULL,
                    title TEXT NOT NULL,
                    date TEXT,
                    tagId TEXT NOT NULL,
                    isCompleted INTEGER NOT NULL DEFAULT 0,
                    completedAt TEXT,
                    recurrenceType TEXT NOT NULL DEFAULT 'none',
                    recurrenceDays TEXT NOT NULL DEFAULT '[]',
                    createdAt TEXT NOT NULL,
                    updatedAt TEXT NOT NULL,
                    isDeleted INTEGER NOT NULL DEFAULT 0,
                    deletedAt TEXT,
                    FOREIGN KEY (tagId) REFERENCES tags (id) ON DELETE RESTRICT
                );
                CREATE TABLE IF NOT EXISTS task_occurrence_completions (
                    taskId TEXT NOT NULL,
                    date TEXT NOT NULL,
                    completedAt TEXT NOT NULL,
                    createdAt TEXT NOT NULL,
                    updatedAt TEXT NOT NULL,
                    PRIMARY KEY (taskId, date),
                    FOREIGN KEY (taskId) REFERENCES tasks (id) ON DELETE CASCADE
                );
                CREATE TABLE IF NOT EXISTS sessions (
                    id TEXT PRIMARY KEY NOT NULL,
                    title TEXT NOT NULL,
                    date TEXT NOT NULL,
                    startTime TEXT NOT NULL,
                    endTime TEXT NOT NULL,
                    durationMinutes INTEGER NOT NULL,
                    taskId TEXT,
                    tagId TEXT NOT NULL,
                    syncStatus TEXT NOT NULL DEFAULT 'pending',
                    createdAt TEXT NOT NULL,
                    updatedAt TEXT NOT NULL,
                    isDeleted INTEGER NOT NULL DEFAULT 0,
                    deletedAt TEXT,
                    FOREIGN KEY (taskId) REFERENCES tasks (id) ON DELETE SET NULL,
                    FOREIGN KEY (tagId) REFERENCES tags (id) ON DELETE RESTRICT
                );
                CREATE TABLE IF NOT EXISTS sync_queue (
                    id TEXT PRIMARY KEY NOT NULL,
                    entityType TEXT NOT NULL,
                    entityId TEXT NOT NULL,
                    endpoint TEXT NOT NULL,
                    method TEXT NOT NULL,
                    payloadJson TEXT NOT NULL,
                    status TEXT NOT NULL,
                    errorMessage TEXT,
                    retryCount INTEGER NOT NULL DEFAULT 0,
                    createdAt TEXT NOT NULL,
                    updatedAt TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS app_settings (
                    key TEXT PRIMARY KEY NOT NULL,
                    value TEXT NOT NULL,
                    updatedAt TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS timer_state (
                    id TEXT PRIMARY KEY NOT NULL,
                    activeMode TEXT NOT NULL,
                    status TEXT NOT NULL,
                    sessionStartedAt TEXT,
                    startedAt TEXT,
                    expectedEndAt TEXT,
                    pausedRemainingSeconds INTEGER,
                    extraSeconds INTEGER NOT NULL DEFAULT 0,
                    selectedTaskId TEXT,
                    selectedTagId TEXT NOT NULL,
                    completedFocusCountInCycle INTEGER NOT NULL DEFAULT 0,
                    focusMinutes INTEGER NOT NULL,
                    shortBreakMinutes INTEGER NOT NULL,
                    longBreakMinutes INTEGER NOT NULL,
                    updatedAt TEXT NOT NULL,
                    FOREIGN KEY (selectedTaskId) REFERENCES tasks (id) ON DELETE SET NULL,
                    FOREIGN KEY (selectedTagId) REFERENCES tags (id) ON DELETE RESTRICT
                );
                CREATE TABLE IF NOT EXISTS stopwatch_state (
                    id TEXT PRIMARY KEY NOT NULL,
                    status TEXT NOT NULL,
                    phase TEXT NOT NULL,
                    sessionStartedAt TEXT,
                    phaseStartedAt TEXT,
                    activeElapsedSeconds INTEGER NOT NULL DEFAULT 0,
                    breakElapsedSeconds INTEGER NOT NULL DEFAULT 0,
                    selectedTaskId TEXT,
                    selectedTagId TEXT NOT NULL,
                    FOREIGN KEY (selectedTaskId) REFERENCES tasks (id) ON DELETE SET NULL,
                    FOREIGN KEY (selectedTagId) REFERENCES tags (id) ON DELETE RESTRICT
                );
                CREATE INDEX IF NOT EXISTS idx_tasks_date ON tasks (date);
                CREATE INDEX IF NOT EXISTS idx_tasks_tag_id ON tasks (tagId);
                CREATE INDEX IF NOT EXISTS idx_tasks_is_deleted ON tasks (isDeleted);
                CREATE INDEX IF NOT EXISTS idx_tags_is_deleted ON tags (isDeleted);
                CREATE INDEX IF NOT EXISTS idx_sessions_date ON sessions (date DESC);
                CREATE INDEX IF NOT EXISTS idx_sessions_is_deleted ON sessions (isDeleted);
                CREATE INDEX IF NOT EXISTS idx_sync_queue_status ON sync_queue (status, updatedAt DESC);
            """)

            try run(
                """
                INSERT OR IGNORE INTO tag_groups (id, name, isCompleted, completedAt, createdAt, updatedAt, isDeleted, deletedAt)
                VALUES (?, ?, 0, NULL, ?, ?, 0, NULL);
                """,
                values: [.text(PomodoroConstants.generalTagGroupID), .text(PomodoroConstants.generalTagGroupName), .text(now), .text(now)]
            )
            try run(
                """
                INSERT OR IGNORE INTO tags (id, name, color, groupId, isCompleted, completedAt, createdAt, updatedAt, isDeleted, deletedAt)
                VALUES (?, ?, ?, ?, 0, NULL, ?, ?, 0, NULL);
                """,
                values: [
                    .text(PomodoroConstants.generalTagID),
                    .text(PomodoroConstants.generalTagName),
                    .text(PomodoroConstants.generalTagColor),
                    .text(PomodoroConstants.generalTagGroupID),
                    .text(now),
                    .text(now)
                ]
            )
            try run(
                """
                INSERT OR IGNORE INTO timer_state (
                    id, activeMode, status, sessionStartedAt, startedAt, expectedEndAt, pausedRemainingSeconds,
                    extraSeconds, selectedTaskId, selectedTagId, completedFocusCountInCycle,
                    focusMinutes, shortBreakMinutes, longBreakMinutes, updatedAt
                ) VALUES ('default', 'focus', 'idle', NULL, NULL, NULL, NULL, 0, NULL, ?, 0, ?, ?, ?, ?);
                """,
                values: [
                    .text(PomodoroConstants.generalTagID),
                    .int(PomodoroConstants.defaultFocusMinutes),
                    .int(PomodoroConstants.defaultShortBreakMinutes),
                    .int(PomodoroConstants.defaultLongBreakMinutes),
                    .text(now)
                ]
            )
            try run(
                """
                INSERT OR IGNORE INTO stopwatch_state (
                    id, status, phase, sessionStartedAt, phaseStartedAt,
                    activeElapsedSeconds, breakElapsedSeconds, selectedTaskId, selectedTagId
                ) VALUES ('default', 'idle', 'active', NULL, NULL, 0, 0, NULL, ?);
                """,
                values: [.text(PomodoroConstants.generalTagID)]
            )
        }
    }

    // MARK: - Tag Groups

    public func listTagGroups(includeDeleted: Bool = false) throws -> [TagGroup] {
        try queue.sync {
            let whereClause = includeDeleted ? "" : "WHERE isDeleted = 0"
            return try query(
                "SELECT id, name, isCompleted, completedAt, createdAt, updatedAt, isDeleted, deletedAt FROM tag_groups \(whereClause) ORDER BY CASE WHEN id = ? THEN 0 ELSE 1 END, name COLLATE NOCASE ASC;",
                values: [.text(PomodoroConstants.generalTagGroupID)]
            ) { stmt in
                TagGroup(
                    id: columnText(stmt, 0) ?? "",
                    name: columnText(stmt, 1) ?? "",
                    isCompleted: (columnInt(stmt, 2) ?? 0) != 0,
                    completedAt: columnText(stmt, 3),
                    createdAt: columnText(stmt, 4) ?? "",
                    updatedAt: columnText(stmt, 5) ?? "",
                    isDeleted: (columnInt(stmt, 6) ?? 0) != 0,
                    deletedAt: columnText(stmt, 7)
                )
            }
        }
    }

    public func saveTagGroup(_ group: TagGroup) throws {
        try queue.sync {
            try run(
                """
                INSERT INTO tag_groups (id, name, isCompleted, completedAt, createdAt, updatedAt, isDeleted, deletedAt)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    name = excluded.name,
                    isCompleted = excluded.isCompleted,
                    completedAt = excluded.completedAt,
                    updatedAt = excluded.updatedAt,
                    isDeleted = excluded.isDeleted,
                    deletedAt = excluded.deletedAt;
                """,
                values: [
                    .text(group.id), .text(group.name), .int(group.isCompleted ? 1 : 0), .text(group.completedAt),
                    .text(group.createdAt), .text(group.updatedAt), .int(group.isDeleted ? 1 : 0), .text(group.deletedAt)
                ]
            )
        }
    }

    // MARK: - Tags

    public func listTags(includeDeleted: Bool = false) throws -> [Tag] {
        try queue.sync {
            let whereClause = includeDeleted ? "" : "WHERE isDeleted = 0"
            return try query(
                "SELECT id, name, color, groupId, isCompleted, completedAt, createdAt, updatedAt, isDeleted, deletedAt FROM tags \(whereClause) ORDER BY CASE WHEN id = ? THEN 0 ELSE 1 END, name COLLATE NOCASE ASC;",
                values: [.text(PomodoroConstants.generalTagID)]
            ) { stmt in
                Tag(
                    id: columnText(stmt, 0) ?? "",
                    name: columnText(stmt, 1) ?? "",
                    color: columnText(stmt, 2) ?? PomodoroConstants.generalTagColor,
                    groupId: columnText(stmt, 3),
                    isCompleted: (columnInt(stmt, 4) ?? 0) != 0,
                    completedAt: columnText(stmt, 5),
                    createdAt: columnText(stmt, 6) ?? "",
                    updatedAt: columnText(stmt, 7) ?? "",
                    isDeleted: (columnInt(stmt, 8) ?? 0) != 0,
                    deletedAt: columnText(stmt, 9)
                )
            }
        }
    }

    public func saveTag(_ tag: Tag) throws {
        try queue.sync {
            try run(
                """
                INSERT INTO tags (id, name, color, groupId, isCompleted, completedAt, createdAt, updatedAt, isDeleted, deletedAt)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    name = excluded.name,
                    color = excluded.color,
                    groupId = excluded.groupId,
                    isCompleted = excluded.isCompleted,
                    completedAt = excluded.completedAt,
                    updatedAt = excluded.updatedAt,
                    isDeleted = excluded.isDeleted,
                    deletedAt = excluded.deletedAt;
                """,
                values: [
                    .text(tag.id), .text(tag.name), .text(tag.color), .text(tag.groupId),
                    .int(tag.isCompleted ? 1 : 0), .text(tag.completedAt),
                    .text(tag.createdAt), .text(tag.updatedAt),
                    .int(tag.isDeleted ? 1 : 0), .text(tag.deletedAt)
                ]
            )
        }
    }

    public func deleteTag(id: String, now: Date = Date()) throws -> DeleteTagResult {
        guard id != PomodoroConstants.generalTagID else {
            throw ValidationError("„Allgemein“ kann nicht gelöscht werden.")
        }
        return try queue.sync {
            let iso = PomodoroDate.toLocalISOString(now)
            try exec("BEGIN IMMEDIATE TRANSACTION;")
            do {
                let taskIds = try query("SELECT id FROM tasks WHERE tagId = ? AND isDeleted = 0;", values: [.text(id)]) {
                    columnText($0, 0) ?? ""
                }
                let sessionIds = try query("SELECT id FROM sessions WHERE tagId = ? AND isDeleted = 0;", values: [.text(id)]) {
                    columnText($0, 0) ?? ""
                }
                try run(
                    "UPDATE tasks SET tagId = ?, updatedAt = ? WHERE tagId = ?;",
                    values: [.text(PomodoroConstants.generalTagID), .text(iso), .text(id)]
                )
                try run(
                    "UPDATE sessions SET tagId = ?, updatedAt = ? WHERE tagId = ?;",
                    values: [.text(PomodoroConstants.generalTagID), .text(iso), .text(id)]
                )
                try run(
                    "UPDATE timer_state SET selectedTagId = ? WHERE selectedTagId = ?;",
                    values: [.text(PomodoroConstants.generalTagID), .text(id)]
                )
                try run(
                    "UPDATE stopwatch_state SET selectedTagId = ? WHERE selectedTagId = ?;",
                    values: [.text(PomodoroConstants.generalTagID), .text(id)]
                )
                try run(
                    "UPDATE tags SET isDeleted = 1, deletedAt = ?, updatedAt = ? WHERE id = ?;",
                    values: [.text(iso), .text(iso), .text(id)]
                )
                try exec("COMMIT;")
                return DeleteTagResult(reassignedTaskIds: taskIds, reassignedSessionIds: sessionIds)
            } catch {
                try? exec("ROLLBACK;")
                throw error
            }
        }
    }

    // MARK: - Tasks & Occurrence Completions

    public func listTasks(includeDeleted: Bool = false) throws -> [PomodoroTask] {
        try queue.sync {
            let whereClause = includeDeleted ? "" : "WHERE isDeleted = 0"
            return try query(
                "SELECT id, title, date, tagId, isCompleted, completedAt, recurrenceType, recurrenceDays, createdAt, updatedAt, isDeleted, deletedAt FROM tasks \(whereClause) ORDER BY COALESCE(date, '9999-99-99') ASC, title COLLATE NOCASE ASC;"
            ) { stmt in
                let rawType = columnText(stmt, 6)
                let rawDays = columnText(stmt, 7) ?? "[]"
                let parsedDays = (try? JSONDecoder().decode([Int].self, from: Data(rawDays.utf8))) ?? []
                let norm = TaskRecurrence.normalize(type: rawType, days: parsedDays)
                return PomodoroTask(
                    id: columnText(stmt, 0) ?? "",
                    title: columnText(stmt, 1) ?? "",
                    date: columnText(stmt, 2),
                    tagId: columnText(stmt, 3) ?? PomodoroConstants.generalTagID,
                    isCompleted: (columnInt(stmt, 4) ?? 0) != 0,
                    completedAt: columnText(stmt, 5),
                    recurrenceType: norm.recurrenceType,
                    recurrenceDays: norm.recurrenceDays,
                    createdAt: columnText(stmt, 8) ?? "",
                    updatedAt: columnText(stmt, 9) ?? "",
                    isDeleted: (columnInt(stmt, 10) ?? 0) != 0,
                    deletedAt: columnText(stmt, 11)
                )
            }
        }
    }

    public func saveTask(_ task: PomodoroTask) throws {
        try queue.sync {
            let norm = TaskRecurrence.normalize(type: task.recurrenceType.rawValue, days: task.recurrenceDays)
            let daysJson = String(data: (try? JSONEncoder().encode(norm.recurrenceDays)) ?? Data("[]".utf8), encoding: .utf8) ?? "[]"
            try run(
                """
                INSERT INTO tasks (id, title, date, tagId, isCompleted, completedAt, recurrenceType, recurrenceDays, createdAt, updatedAt, isDeleted, deletedAt)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    title = excluded.title,
                    date = excluded.date,
                    tagId = excluded.tagId,
                    isCompleted = excluded.isCompleted,
                    completedAt = excluded.completedAt,
                    recurrenceType = excluded.recurrenceType,
                    recurrenceDays = excluded.recurrenceDays,
                    updatedAt = excluded.updatedAt,
                    isDeleted = excluded.isDeleted,
                    deletedAt = excluded.deletedAt;
                """,
                values: [
                    .text(task.id), .text(task.title), .text(task.date), .text(task.tagId),
                    .int(task.isCompleted ? 1 : 0), .text(task.completedAt),
                    .text(norm.recurrenceType.rawValue), .text(daysJson),
                    .text(task.createdAt), .text(task.updatedAt),
                    .int(task.isDeleted ? 1 : 0), .text(task.deletedAt)
                ]
            )
        }
    }

    public func deleteTask(id: String, now: Date = Date()) throws -> DeleteTaskResult {
        try queue.sync {
            let iso = PomodoroDate.toLocalISOString(now)
            try exec("BEGIN IMMEDIATE TRANSACTION;")
            do {
                let sessionIds = try query("SELECT id FROM sessions WHERE taskId = ? AND isDeleted = 0;", values: [.text(id)]) {
                    columnText($0, 0) ?? ""
                }
                try run("UPDATE sessions SET taskId = NULL, updatedAt = ? WHERE taskId = ?;", values: [.text(iso), .text(id)])
                try run("UPDATE timer_state SET selectedTaskId = NULL WHERE selectedTaskId = ?;", values: [.text(id)])
                try run("UPDATE stopwatch_state SET selectedTaskId = NULL WHERE selectedTaskId = ?;", values: [.text(id)])
                try run("UPDATE tasks SET isDeleted = 1, deletedAt = ?, updatedAt = ? WHERE id = ?;", values: [.text(iso), .text(iso), .text(id)])
                try exec("COMMIT;")
                return DeleteTaskResult(affectedSessionIds: sessionIds)
            } catch {
                try? exec("ROLLBACK;")
                throw error
            }
        }
    }

    public func listOccurrenceCompletions() throws -> [TaskOccurrenceCompletion] {
        try queue.sync {
            try query("SELECT taskId, date, completedAt, createdAt, updatedAt FROM task_occurrence_completions;") { stmt in
                TaskOccurrenceCompletion(
                    taskId: columnText(stmt, 0) ?? "",
                    date: columnText(stmt, 1) ?? "",
                    completedAt: columnText(stmt, 2) ?? "",
                    createdAt: columnText(stmt, 3) ?? "",
                    updatedAt: columnText(stmt, 4) ?? ""
                )
            }
        }
    }

    public func setOccurrenceCompletion(taskId: String, dateKey: String, isCompleted: Bool, now: Date = Date()) throws {
        try queue.sync {
            if isCompleted {
                let iso = PomodoroDate.toLocalISOString(now)
                try run(
                    """
                    INSERT INTO task_occurrence_completions (taskId, date, completedAt, createdAt, updatedAt)
                    VALUES (?, ?, ?, ?, ?)
                    ON CONFLICT(taskId, date) DO UPDATE SET completedAt = excluded.completedAt, updatedAt = excluded.updatedAt;
                    """,
                    values: [.text(taskId), .text(dateKey), .text(iso), .text(iso), .text(iso)]
                )
            } else {
                try run(
                    "DELETE FROM task_occurrence_completions WHERE taskId = ? AND date = ?;",
                    values: [.text(taskId), .text(dateKey)]
                )
            }
        }
    }

    // MARK: - Sessions

    public func listSessions(includeDeleted: Bool = false) throws -> [Session] {
        try queue.sync {
            let whereClause = includeDeleted ? "" : "WHERE isDeleted = 0"
            return try query(
                "SELECT id, title, date, startTime, endTime, durationMinutes, taskId, tagId, syncStatus, createdAt, updatedAt, isDeleted, deletedAt FROM sessions \(whereClause) ORDER BY startTime DESC;"
            ) { stmt in
                Session(
                    id: columnText(stmt, 0) ?? "",
                    title: columnText(stmt, 1) ?? "",
                    date: columnText(stmt, 2) ?? "",
                    startTime: columnText(stmt, 3) ?? "",
                    endTime: columnText(stmt, 4) ?? "",
                    durationMinutes: columnInt(stmt, 5) ?? 0,
                    taskId: columnText(stmt, 6),
                    tagId: columnText(stmt, 7) ?? PomodoroConstants.generalTagID,
                    syncStatus: SyncStatus(rawValue: columnText(stmt, 8) ?? "pending") ?? .pending,
                    createdAt: columnText(stmt, 9) ?? "",
                    updatedAt: columnText(stmt, 10) ?? "",
                    isDeleted: (columnInt(stmt, 11) ?? 0) != 0,
                    deletedAt: columnText(stmt, 12)
                )
            }
        }
    }

    public func saveSession(_ session: Session) throws {
        try queue.sync {
            try run(
                """
                INSERT INTO sessions (id, title, date, startTime, endTime, durationMinutes, taskId, tagId, syncStatus, createdAt, updatedAt, isDeleted, deletedAt)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    title = excluded.title,
                    date = excluded.date,
                    startTime = excluded.startTime,
                    endTime = excluded.endTime,
                    durationMinutes = excluded.durationMinutes,
                    taskId = excluded.taskId,
                    tagId = excluded.tagId,
                    syncStatus = excluded.syncStatus,
                    updatedAt = excluded.updatedAt,
                    isDeleted = excluded.isDeleted,
                    deletedAt = excluded.deletedAt;
                """,
                values: [
                    .text(session.id), .text(session.title), .text(session.date),
                    .text(session.startTime), .text(session.endTime), .int(session.durationMinutes),
                    .text(session.taskId), .text(session.tagId), .text(session.syncStatus.rawValue),
                    .text(session.createdAt), .text(session.updatedAt),
                    .int(session.isDeleted ? 1 : 0), .text(session.deletedAt)
                ]
            )
        }
    }

    public func updateSessionSyncStatus(id: String, status: SyncStatus) throws {
        try queue.sync {
            try run("UPDATE sessions SET syncStatus = ? WHERE id = ?;", values: [.text(status.rawValue), .text(id)])
        }
    }

    // MARK: - Timer & Stopwatch State

    public func loadTimerState() throws -> TimerStateRecord {
        try queue.sync {
            let rows = try query(
                "SELECT id, activeMode, status, sessionStartedAt, startedAt, expectedEndAt, pausedRemainingSeconds, extraSeconds, selectedTaskId, selectedTagId, completedFocusCountInCycle, focusMinutes, shortBreakMinutes, longBreakMinutes, updatedAt FROM timer_state WHERE id = 'default';"
            ) { stmt in
                TimerStateRecord(
                    id: columnText(stmt, 0) ?? "default",
                    activeMode: TimerMode(rawValue: columnText(stmt, 1) ?? "focus") ?? .focus,
                    status: TimerStatus(rawValue: columnText(stmt, 2) ?? "idle") ?? .idle,
                    sessionStartedAt: columnText(stmt, 3),
                    startedAt: columnText(stmt, 4),
                    expectedEndAt: columnText(stmt, 5),
                    pausedRemainingSeconds: columnInt(stmt, 6),
                    extraSeconds: columnInt(stmt, 7) ?? 0,
                    selectedTaskId: columnText(stmt, 8),
                    selectedTagId: columnText(stmt, 9) ?? PomodoroConstants.generalTagID,
                    completedFocusCountInCycle: columnInt(stmt, 10) ?? 0,
                    focusMinutes: columnInt(stmt, 11) ?? PomodoroConstants.defaultFocusMinutes,
                    shortBreakMinutes: columnInt(stmt, 12) ?? PomodoroConstants.defaultShortBreakMinutes,
                    longBreakMinutes: columnInt(stmt, 13) ?? PomodoroConstants.defaultLongBreakMinutes,
                    updatedAt: columnText(stmt, 14) ?? PomodoroDate.toLocalISOString()
                )
            }
            return rows.first ?? TimerEngine.createDefaultState()
        }
    }

    public func saveTimerState(_ state: TimerStateRecord) throws {
        try queue.sync {
            try run(
                """
                INSERT INTO timer_state (
                    id, activeMode, status, sessionStartedAt, startedAt, expectedEndAt, pausedRemainingSeconds,
                    extraSeconds, selectedTaskId, selectedTagId, completedFocusCountInCycle,
                    focusMinutes, shortBreakMinutes, longBreakMinutes, updatedAt
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    activeMode = excluded.activeMode,
                    status = excluded.status,
                    sessionStartedAt = excluded.sessionStartedAt,
                    startedAt = excluded.startedAt,
                    expectedEndAt = excluded.expectedEndAt,
                    pausedRemainingSeconds = excluded.pausedRemainingSeconds,
                    extraSeconds = excluded.extraSeconds,
                    selectedTaskId = excluded.selectedTaskId,
                    selectedTagId = excluded.selectedTagId,
                    completedFocusCountInCycle = excluded.completedFocusCountInCycle,
                    focusMinutes = excluded.focusMinutes,
                    shortBreakMinutes = excluded.shortBreakMinutes,
                    longBreakMinutes = excluded.longBreakMinutes,
                    updatedAt = excluded.updatedAt;
                """,
                values: [
                    .text(state.id), .text(state.activeMode.rawValue), .text(state.status.rawValue),
                    .text(state.sessionStartedAt), .text(state.startedAt), .text(state.expectedEndAt),
                    .int(state.pausedRemainingSeconds), .int(state.extraSeconds),
                    .text(state.selectedTaskId), .text(state.selectedTagId),
                    .int(state.completedFocusCountInCycle), .int(state.focusMinutes),
                    .int(state.shortBreakMinutes), .int(state.longBreakMinutes), .text(state.updatedAt)
                ]
            )
        }
    }

    public func loadStopwatchState() throws -> StopwatchStateRecord {
        try queue.sync {
            let rows = try query(
                "SELECT id, status, phase, sessionStartedAt, phaseStartedAt, activeElapsedSeconds, breakElapsedSeconds, selectedTaskId, selectedTagId FROM stopwatch_state WHERE id = 'default';"
            ) { stmt in
                StopwatchStateRecord(
                    id: columnText(stmt, 0) ?? "default",
                    status: StopwatchStatus(rawValue: columnText(stmt, 1) ?? "idle") ?? .idle,
                    phase: StopwatchPhase(rawValue: columnText(stmt, 2) ?? "active") ?? .active,
                    sessionStartedAt: columnText(stmt, 3),
                    phaseStartedAt: columnText(stmt, 4),
                    activeElapsedSeconds: columnInt(stmt, 5) ?? 0,
                    breakElapsedSeconds: columnInt(stmt, 6) ?? 0,
                    selectedTaskId: columnText(stmt, 7),
                    selectedTagId: columnText(stmt, 8) ?? PomodoroConstants.generalTagID
                )
            }
            return rows.first ?? StopwatchStateRecord()
        }
    }

    public func saveStopwatchState(_ state: StopwatchStateRecord) throws {
        try queue.sync {
            try run(
                """
                INSERT INTO stopwatch_state (
                    id, status, phase, sessionStartedAt, phaseStartedAt,
                    activeElapsedSeconds, breakElapsedSeconds, selectedTaskId, selectedTagId
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    status = excluded.status,
                    phase = excluded.phase,
                    sessionStartedAt = excluded.sessionStartedAt,
                    phaseStartedAt = excluded.phaseStartedAt,
                    activeElapsedSeconds = excluded.activeElapsedSeconds,
                    breakElapsedSeconds = excluded.breakElapsedSeconds,
                    selectedTaskId = excluded.selectedTaskId,
                    selectedTagId = excluded.selectedTagId;
                """,
                values: [
                    .text(state.id), .text(state.status.rawValue), .text(state.phase.rawValue),
                    .text(state.sessionStartedAt), .text(state.phaseStartedAt),
                    .int(state.activeElapsedSeconds), .int(state.breakElapsedSeconds),
                    .text(state.selectedTaskId), .text(state.selectedTagId)
                ]
            )
        }
    }

    // MARK: - Sync Queue

    public func enqueueSyncItem(_ item: SyncQueueItem) throws {
        try queue.sync {
            try run(
                """
                INSERT INTO sync_queue (id, entityType, entityId, endpoint, method, payloadJson, status, errorMessage, retryCount, createdAt, updatedAt)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    status = excluded.status,
                    errorMessage = excluded.errorMessage,
                    retryCount = excluded.retryCount,
                    updatedAt = excluded.updatedAt;
                """,
                values: [
                    .text(item.id), .text(item.entityType), .text(item.entityId), .text(item.endpoint),
                    .text(item.method), .text(item.payloadJson), .text(item.status.rawValue),
                    .text(item.errorMessage), .int(item.retryCount), .text(item.createdAt), .text(item.updatedAt)
                ]
            )
        }
    }

    public func listSyncQueue(onlyUnsynced: Bool = false) throws -> [SyncQueueItem] {
        try queue.sync {
            let clause = onlyUnsynced ? "WHERE status != 'synced'" : ""
            return try query(
                "SELECT id, entityType, entityId, endpoint, method, payloadJson, status, errorMessage, retryCount, createdAt, updatedAt FROM sync_queue \(clause) ORDER BY createdAt ASC, updatedAt ASC;"
            ) { stmt in
                SyncQueueItem(
                    id: columnText(stmt, 0) ?? "",
                    entityType: columnText(stmt, 1) ?? "",
                    entityId: columnText(stmt, 2) ?? "",
                    endpoint: columnText(stmt, 3) ?? "",
                    method: columnText(stmt, 4) ?? "POST",
                    payloadJson: columnText(stmt, 5) ?? "{}",
                    status: SyncStatus(rawValue: columnText(stmt, 6) ?? "pending") ?? .pending,
                    errorMessage: columnText(stmt, 7),
                    retryCount: columnInt(stmt, 8) ?? 0,
                    createdAt: columnText(stmt, 9) ?? "",
                    updatedAt: columnText(stmt, 10) ?? ""
                )
            }
        }
    }

    public func deleteSyncQueueItem(id: String) throws {
        try queue.sync {
            try run("DELETE FROM sync_queue WHERE id = ?;", values: [.text(id)])
        }
    }

    public func clearSyncedQueueItems() throws {
        try queue.sync {
            try run("DELETE FROM sync_queue WHERE status = 'synced';")
        }
    }

    // MARK: - Settings

    public func getSetting(_ key: String) throws -> String? {
        try queue.sync {
            try query("SELECT value FROM app_settings WHERE key = ?;", values: [.text(key)]) { columnText($0, 0) ?? "" }.first
        }
    }

    public func setSetting(_ key: String, value: String, now: Date = Date()) throws {
        try queue.sync {
            let iso = PomodoroDate.toLocalISOString(now)
            try run(
                """
                INSERT INTO app_settings (key, value, updatedAt) VALUES (?, ?, ?)
                ON CONFLICT(key) DO UPDATE SET value = excluded.value, updatedAt = excluded.updatedAt;
                """,
                values: [.text(key), .text(value), .text(iso)]
            )
        }
    }

    public func loadSettings() throws -> AppSettings {
        var s = AppSettings()
        if let url = try getSetting("backendUrl"), !url.isEmpty { s.backendUrl = url }
        if let rawTheme = try getSetting("theme"), let t = PomodoroThemeName(rawValue: rawTheme) { s.theme = t }
        if let v = try getSetting("glassEffectsEnabled") { s.glassEffectsEnabled = (v != "false") }
        if let v = try getSetting("autoSwitchToBreaks") { s.autoSwitchToBreaks = (v != "false") }
        if let v = try getSetting("liveTimerSyncEnabled") { s.liveTimerSyncEnabled = (v == "true") }
        if let v = try getSetting("showMenuBarItem") { s.showMenuBarItem = (v != "false") }
        if let raw = try getSetting("menuBarDisplayMode"), let m = MenuBarDisplayMode(rawValue: raw) { s.menuBarDisplayMode = m }
        if let raw = try getSetting("dockBadgeMode"), let d = DockBadgeMode(rawValue: raw) { s.dockBadgeMode = d }
        if let v = try getSetting("hideDockIconWhenClosed") { s.hideDockIconWhenClosed = (v == "true") }
        if let v = try getSetting("globalHotkeysEnabled") { s.globalHotkeysEnabled = (v != "false") }
        if let v = try getSetting("notifyOnFocusEnd") { s.notifications.notifyOnFocusEnd = (v != "false") }
        if let v = try getSetting("notifyOnBreakEnd") { s.notifications.notifyOnBreakEnd = (v != "false") }
        if let v = try getSetting("playSoundOnEnd") { s.notifications.playSoundOnEnd = (v != "false") }
        if let v = try getSetting("dailyFocusGoalHours"), v != "off", let hrs = Double(v), hrs > 0 {
            s.notifications.dailyFocusGoalHours = hrs
        }
        if let v = try getSetting("triggerLaMetricOnDailyGoal") { s.notifications.triggerLaMetricOnDailyGoal = (v != "false") }
        s.dailyFocusGoalNotifiedDate = try getSetting("dailyFocusGoalNotifiedDate")
        s.dailyFocusGoalHookDate = try getSetting("dailyFocusGoalHookDate")
        return s
    }

    public func saveSettings(_ s: AppSettings) throws {
        try setSetting("backendUrl", value: s.backendUrl)
        try setSetting("theme", value: s.theme.rawValue)
        try setSetting("glassEffectsEnabled", value: s.glassEffectsEnabled ? "true" : "false")
        try setSetting("autoSwitchToBreaks", value: s.autoSwitchToBreaks ? "true" : "false")
        try setSetting("liveTimerSyncEnabled", value: s.liveTimerSyncEnabled ? "true" : "false")
        try setSetting("showMenuBarItem", value: s.showMenuBarItem ? "true" : "false")
        try setSetting("menuBarDisplayMode", value: s.menuBarDisplayMode.rawValue)
        try setSetting("dockBadgeMode", value: s.dockBadgeMode.rawValue)
        try setSetting("hideDockIconWhenClosed", value: s.hideDockIconWhenClosed ? "true" : "false")
        try setSetting("globalHotkeysEnabled", value: s.globalHotkeysEnabled ? "true" : "false")
        try setSetting("notifyOnFocusEnd", value: s.notifications.notifyOnFocusEnd ? "true" : "false")
        try setSetting("notifyOnBreakEnd", value: s.notifications.notifyOnBreakEnd ? "true" : "false")
        try setSetting("playSoundOnEnd", value: s.notifications.playSoundOnEnd ? "true" : "false")
        try setSetting("dailyFocusGoalHours", value: s.notifications.dailyFocusGoalHours.map { String($0) } ?? "off")
        try setSetting("triggerLaMetricOnDailyGoal", value: s.notifications.triggerLaMetricOnDailyGoal ? "true" : "false")
        if let d = s.dailyFocusGoalNotifiedDate { try setSetting("dailyFocusGoalNotifiedDate", value: d) }
        if let d = s.dailyFocusGoalHookDate { try setSetting("dailyFocusGoalHookDate", value: d) }
    }

    // MARK: - Downsync Merge (`GET /entries`)

    public func applyDownsyncEntries(_ entries: EntriesResponse, now: Date = Date()) throws {
        try queue.sync {
            try exec("BEGIN IMMEDIATE TRANSACTION;")
            do {
                // 1. Tag groups
                for raw in entries.tagGroups ?? [] {
                    let existing = try query("SELECT updatedAt FROM tag_groups WHERE id = ?;", values: [.text(raw.id)]) {
                        columnText($0, 0) ?? ""
                    }.first
                    if let existing = existing, raw.updatedAt <= existing { continue }
                    let isCompleted = raw.id == PomodoroConstants.generalTagGroupID ? false : (raw.isCompleted ?? false)
                    let isDeleted = raw.isDeleted ?? false
                    try run(
                        """
                        INSERT INTO tag_groups (id, name, isCompleted, completedAt, createdAt, updatedAt, isDeleted, deletedAt)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                        ON CONFLICT(id) DO UPDATE SET
                            name = excluded.name,
                            isCompleted = excluded.isCompleted,
                            completedAt = excluded.completedAt,
                            createdAt = excluded.createdAt,
                            updatedAt = excluded.updatedAt,
                            isDeleted = excluded.isDeleted,
                            deletedAt = excluded.deletedAt;
                        """,
                        values: [
                            .text(raw.id), .text(raw.name), .int(isCompleted ? 1 : 0),
                            .text(isCompleted ? (raw.completedAt ?? raw.updatedAt) : nil),
                            .text(raw.createdAt), .text(raw.updatedAt),
                            .int(isDeleted ? 1 : 0), .text(raw.deletedAt)
                        ]
                    )
                }

                // 2. Tags (normalize Allgemein)
                var tagIdMap: [String: String] = [:]
                var availableTagIds = Set(try query("SELECT id FROM tags;") { columnText($0, 0) ?? "" })
                availableTagIds.insert(PomodoroConstants.generalTagID)

                for raw in entries.tags {
                    let isGeneral = raw.id == PomodoroConstants.generalTagID ||
                        (raw.name.trimmingCharacters(in: .whitespaces).lowercased() == PomodoroConstants.generalTagName.lowercased()
                         && (raw.groupId == nil || raw.groupId == PomodoroConstants.generalTagGroupID))
                    let normId = isGeneral ? PomodoroConstants.generalTagID : raw.id
                    tagIdMap[raw.id] = normId
                    availableTagIds.insert(normId)

                    let existing = try query("SELECT updatedAt FROM tags WHERE id = ?;", values: [.text(normId)]) {
                        columnText($0, 0) ?? ""
                    }.first
                    if let existing = existing, raw.updatedAt <= existing { continue }

                    let isCompleted = normId == PomodoroConstants.generalTagID ? false : (raw.isCompleted ?? false)
                    let isDeleted = normId == PomodoroConstants.generalTagID ? false : (raw.isDeleted ?? false)
                    let name = normId == PomodoroConstants.generalTagID ? PomodoroConstants.generalTagName : raw.name.trimmingCharacters(in: .whitespacesAndNewlines)

                    try run(
                        """
                        INSERT INTO tags (id, name, color, groupId, isCompleted, completedAt, createdAt, updatedAt, isDeleted, deletedAt)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                        ON CONFLICT(id) DO UPDATE SET
                            name = excluded.name,
                            color = excluded.color,
                            groupId = excluded.groupId,
                            isCompleted = excluded.isCompleted,
                            completedAt = excluded.completedAt,
                            createdAt = excluded.createdAt,
                            updatedAt = excluded.updatedAt,
                            isDeleted = excluded.isDeleted,
                            deletedAt = excluded.deletedAt;
                        """,
                        values: [
                            .text(normId), .text(name), .text(raw.color), .text(raw.groupId),
                            .int(isCompleted ? 1 : 0), .text(isCompleted ? (raw.completedAt ?? raw.updatedAt) : nil),
                            .text(raw.createdAt), .text(raw.updatedAt),
                            .int(isDeleted ? 1 : 0), .text(raw.deletedAt)
                        ]
                    )
                }

                // 3. Tasks
                var availableTaskIds = Set(try query("SELECT id FROM tasks;") { columnText($0, 0) ?? "" })
                for raw in entries.tasks {
                    availableTaskIds.insert(raw.id)
                    let existing = try query("SELECT updatedAt FROM tasks WHERE id = ?;", values: [.text(raw.id)]) {
                        columnText($0, 0) ?? ""
                    }.first
                    if let existing = existing, raw.updatedAt <= existing { continue }

                    let mappedTag = tagIdMap[raw.tagId] ?? raw.tagId
                    let safeTag = availableTagIds.contains(mappedTag) ? mappedTag : PomodoroConstants.generalTagID
                    let norm = TaskRecurrence.normalize(type: raw.recurrenceType, days: raw.recurrenceDays)
                    let daysJson = String(data: (try? JSONEncoder().encode(norm.recurrenceDays)) ?? Data("[]".utf8), encoding: .utf8) ?? "[]"
                    let isDeleted = raw.isDeleted ?? false

                    try run(
                        """
                        INSERT INTO tasks (id, title, date, tagId, isCompleted, completedAt, recurrenceType, recurrenceDays, createdAt, updatedAt, isDeleted, deletedAt)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                        ON CONFLICT(id) DO UPDATE SET
                            title = excluded.title,
                            date = excluded.date,
                            tagId = excluded.tagId,
                            isCompleted = excluded.isCompleted,
                            completedAt = excluded.completedAt,
                            recurrenceType = excluded.recurrenceType,
                            recurrenceDays = excluded.recurrenceDays,
                            createdAt = excluded.createdAt,
                            updatedAt = excluded.updatedAt,
                            isDeleted = excluded.isDeleted,
                            deletedAt = excluded.deletedAt;
                        """,
                        values: [
                            .text(raw.id), .text(raw.title), .text(raw.date), .text(safeTag),
                            .int(raw.isCompleted ? 1 : 0), .text(raw.isCompleted ? raw.updatedAt : nil),
                            .text(norm.recurrenceType.rawValue), .text(daysJson),
                            .text(raw.createdAt), .text(raw.updatedAt),
                            .int(isDeleted ? 1 : 0), .text(raw.deletedAt)
                        ]
                    )
                }

                // 4. Sessions
                var remoteSessionIds = Set<String>()
                for raw in entries.sessions {
                    remoteSessionIds.insert(raw.id)
                    let existing = try query("SELECT updatedAt FROM sessions WHERE id = ?;", values: [.text(raw.id)]) {
                        columnText($0, 0) ?? ""
                    }.first
                    if let existing = existing, raw.updatedAt <= existing { continue }

                    let mappedTag = tagIdMap[raw.tagId] ?? raw.tagId
                    let safeTag = availableTagIds.contains(mappedTag) ? mappedTag : PomodoroConstants.generalTagID
                    let safeTask: String? = raw.taskId.flatMap { availableTaskIds.contains($0) ? $0 : nil }
                    let isDeleted = raw.isDeleted ?? false

                    try run(
                        """
                        INSERT INTO sessions (id, title, date, startTime, endTime, durationMinutes, taskId, tagId, syncStatus, createdAt, updatedAt, isDeleted, deletedAt)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'synced', ?, ?, ?, ?)
                        ON CONFLICT(id) DO UPDATE SET
                            title = excluded.title,
                            date = excluded.date,
                            startTime = excluded.startTime,
                            endTime = excluded.endTime,
                            durationMinutes = excluded.durationMinutes,
                            taskId = excluded.taskId,
                            tagId = excluded.tagId,
                            syncStatus = 'synced',
                            createdAt = excluded.createdAt,
                            updatedAt = excluded.updatedAt,
                            isDeleted = excluded.isDeleted,
                            deletedAt = excluded.deletedAt;
                        """,
                        values: [
                            .text(raw.id), .text(raw.title), .text(raw.date),
                            .text(raw.startTime), .text(raw.endTime), .int(raw.durationMinutes),
                            .text(safeTask), .text(safeTag),
                            .text(raw.createdAt), .text(raw.updatedAt),
                            .int(isDeleted ? 1 : 0), .text(raw.deletedAt)
                        ]
                    )
                }

                // Mark previously synced sessions missing from server as deleted
                let localSynced = try query("SELECT id FROM sessions WHERE isDeleted = 0 AND syncStatus = 'synced';") {
                    columnText($0, 0) ?? ""
                }
                let iso = PomodoroDate.toLocalISOString(now)
                for localId in localSynced where !remoteSessionIds.contains(localId) {
                    try run(
                        "UPDATE sessions SET isDeleted = 1, deletedAt = ?, updatedAt = ? WHERE id = ?;",
                        values: [.text(iso), .text(iso), .text(localId)]
                    )
                }

                try exec("COMMIT;")
            } catch {
                try? exec("ROLLBACK;")
                throw error
            }
        }
    }
}
