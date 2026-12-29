import AppKit
import Foundation
import PomodoroCore

extension Notification.Name {
    static let pomodoroDataDidChange = Notification.Name("de.cvl.pomodoro-mac.dataDidChange")
    static let pomodoroTickDidFire = Notification.Name("de.cvl.pomodoro-mac.tickDidFire")
    static let pomodoroThemeDidChange = Notification.Name("de.cvl.pomodoro-mac.themeDidChange")
    static let pomodoroTaskbarSettingDidChange = Notification.Name("de.cvl.pomodoro-mac.taskbarSettingDidChange")
    static let pomodoroToastDidPost = Notification.Name("de.cvl.pomodoro-mac.toastDidPost")
}

struct ToastMessage {
    let text: String
    let isError: Bool
}

/// Central macOS application state coordinating local SQLite storage, timer/stopwatch engines,
/// sync queue, downsync, live-timer sync, notifications, and Demo Mode.
final class AppState {
    private(set) var db: SQLiteDatabase
    private let keychain: KeychainStore
    private let api: PomodoroAPIClient
    private let liveSync: LiveTimerSyncCoordinator
    private let encoder = JSONEncoder()

    private var tickTimer: Timer?
    private var livePollTimer: Timer?
    private var isFlushingQueue = false
    private var isSyncingNow = false

    private(set) var isDemoMode: Bool = false
    private(set) var settings: AppSettings = AppSettings()
    private(set) var tagGroups: [TagGroup] = []
    private(set) var tags: [Tag] = []
    private(set) var tasks: [PomodoroTask] = []
    private(set) var occurrenceCompletions: [TaskOccurrenceCompletion] = []
    private(set) var sessions: [Session] = []
    private(set) var deletedSessions: [Session] = []
    private(set) var syncQueue: [SyncQueueItem] = []
    private(set) var timerState: TimerStateRecord = TimerEngine.createDefaultState()
    private(set) var stopwatchState: StopwatchStateRecord = StopwatchStateRecord()
    private(set) var lastSyncDate: Date?
    private(set) var lastSyncError: String?
    private(set) var userId: String?

    var palette: PomodoroPalette {
        PomodoroPalette.palette(for: settings.theme)
    }

    var isSyncBusy: Bool { isSyncingNow }

    init(inMemoryDemo: Bool = false) {
        self.keychain = KeychainStore(inMemoryOnly: inMemoryDemo)
        self.api = PomodoroAPIClient()
        let deviceId = keychain.loadOrCreateDeviceId()
        self.liveSync = LiveTimerSyncCoordinator(api: api, deviceId: deviceId)

        if inMemoryDemo {
            self.db = try! SQLiteDatabase(inMemory: true)
            self.isDemoMode = true
            try? DemoData.populate(into: db)
        } else {
            do {
                self.db = try SQLiteDatabase(inMemory: false)
            } catch {
                self.db = try! SQLiteDatabase(inMemory: true)
            }
        }

        self.userId = inMemoryDemo ? "demo-0000-4000-8000-000000000001" : keychain.loadUserId()
        configureLiveSyncBindings()
        reloadAllFromDB()
        startTimers()
    }

    deinit {
        tickTimer?.invalidate()
        livePollTimer?.invalidate()
    }

    // MARK: - Live Sync & Tick Timers

    private func configureLiveSyncBindings() {
        liveSync.getConfig = { [weak self] in
            guard let self = self else { return (false, PomodoroConstants.defaultBackendURL, nil) }
            let enabled = !self.isDemoMode && self.settings.liveTimerSyncEnabled && !(self.userId ?? "").isEmpty
            return (enabled, self.settings.backendUrl, self.userId)
        }
        liveSync.getLocalStates = { [weak self] in
            guard let self = self else { return (TimerEngine.createDefaultState(), StopwatchStateRecord()) }
            return (self.timerState, self.stopwatchState)
        }
        liveSync.applyRemoteStates = { [weak self] remoteTimer, remoteSw in
            guard let self = self else { return }
            if let rt = remoteTimer {
                self.applyRemoteTimerState(rt)
            }
            if let rs = remoteSw {
                self.applyRemoteStopwatchState(rs)
            }
        }
    }

    private func startTimers() {
        let tick = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.handleTick()
        }
        RunLoop.main.add(tick, forMode: .common)
        self.tickTimer = tick

        let poll = Timer(timeInterval: PomodoroConstants.liveTimerPollInterval, repeats: true) { [weak self] _ in
            guard let self = self, !self.isDemoMode, self.settings.liveTimerSyncEnabled else { return }
            self.liveSync.pull()
        }
        RunLoop.main.add(poll, forMode: .common)
        self.livePollTimer = poll
    }

    private func handleTick() {
        if TimerEngine.isExpired(timerState) {
            completeTimerIfExpired()
        }
        NotificationCenter.default.post(name: .pomodoroTickDidFire, object: self)
    }

    // MARK: - Reload & Demo Mode

    func reloadAllFromDB() {
        settings = (try? db.loadSettings()) ?? AppSettings()
        tagGroups = (try? db.listTagGroups()) ?? []
        tags = (try? db.listTags()) ?? []
        tasks = (try? db.listTasks()) ?? []
        occurrenceCompletions = (try? db.listOccurrenceCompletions()) ?? []
        let allSessions = (try? db.listSessions(includeDeleted: true)) ?? []
        sessions = allSessions.filter { !$0.isDeleted }
        deletedSessions = allSessions.filter { $0.isDeleted }
        syncQueue = (try? db.listSyncQueue()) ?? []
        timerState = (try? db.loadTimerState()) ?? TimerEngine.createDefaultState()
        stopwatchState = (try? db.loadStopwatchState()) ?? StopwatchStateRecord()
        sanitizeSelectedReferences()
        postDataChanged()
    }

    func setDemoMode(_ enabled: Bool) {
        guard enabled != isDemoMode else { return }
        isDemoMode = enabled
        if enabled {
            if let memDB = try? SQLiteDatabase(inMemory: true) {
                try? DemoData.populate(into: memDB)
                db = memDB
            }
            postToast("Demo-Modus mit erfundenen Daten aktiv")
        } else {
            if let realDB = try? SQLiteDatabase(inMemory: false) {
                db = realDB
            }
            userId = keychain.loadUserId()
            postToast("Lokaler Modus aktiviert")
        }
        reloadAllFromDB()
        NotificationCenter.default.post(name: .pomodoroThemeDidChange, object: self)
        NotificationCenter.default.post(name: .pomodoroTaskbarSettingDidChange, object: self)
    }

    private func sanitizeSelectedReferences() {
        let validTagIds = Set(tags.filter { !$0.isCompleted && !$0.isDeleted }.map { $0.id })
        let validTaskIds = Set(tasks.filter { !$0.isCompleted && !$0.isDeleted }.map { $0.id })

        if let tid = timerState.selectedTaskId, !validTaskIds.contains(tid) {
            timerState.selectedTaskId = nil
        }
        if !validTagIds.contains(timerState.selectedTagId) {
            timerState.selectedTagId = PomodoroConstants.generalTagID
        }
        if let tid = stopwatchState.selectedTaskId, !validTaskIds.contains(tid) {
            stopwatchState.selectedTaskId = nil
        }
        if !validTagIds.contains(stopwatchState.selectedTagId) {
            stopwatchState.selectedTagId = PomodoroConstants.generalTagID
        }
    }

    // MARK: - Lookups & Computed Metrics

    var activeTags: [Tag] {
        tags.filter { !$0.isDeleted && !$0.isCompleted }
    }

    func tag(by id: String) -> Tag? {
        tags.first { $0.id == id }
    }

    func task(by id: String?) -> PomodoroTask? {
        guard let id = id else { return nil }
        return tasks.first { $0.id == id && !$0.isDeleted }
    }

    func todayFocusMinutes(now: Date = Date()) -> Int {
        let today = PomodoroDate.todayDateKey(now)
        return sessions.filter { !$0.isDeleted && $0.date == today }.reduce(0) { $0 + $1.durationMinutes }
    }

    func currentStreak(now: Date = Date()) -> Int {
        StatsCalculator.computeFocusStreak(sessions: sessions, todayKey: PomodoroDate.todayDateKey(now))
    }

    func todayOpenTasks(now: Date = Date()) -> [PomodoroTask] {
        let today = PomodoroDate.todayDateKey(now)
        let lookup = TaskRecurrence.completionLookup(occurrenceCompletions)
        var list: [PomodoroTask] = []
        for t in tasks where !t.isDeleted {
            if TaskRecurrence.isRecurring(t) {
                if TaskRecurrence.doesOccur(t, on: today), !TaskRecurrence.isCompleted(t, on: today, lookup: lookup) {
                    list.append(t)
                }
            } else if !t.isCompleted, let d = t.date, d <= today {
                list.append(t)
            }
        }
        return list.sorted { ($0.date ?? "9999-99-99") < ($1.date ?? "9999-99-99") }
    }

    func menuBarPresentation(now: Date = Date()) -> MenuBarPresentation {
        MenuBarPresenter.build(
            timer: timerState,
            stopwatch: stopwatchState,
            todayFocusMinutes: todayFocusMinutes(now: now),
            dailyGoalHours: settings.notifications.dailyFocusGoalHours,
            displayMode: settings.menuBarDisplayMode,
            dockBadgeMode: settings.dockBadgeMode,
            timerTaskTitle: task(by: timerState.selectedTaskId)?.title,
            timerTagName: tag(by: timerState.selectedTagId)?.name,
            stopwatchTaskTitle: task(by: stopwatchState.selectedTaskId)?.title,
            stopwatchTagName: tag(by: stopwatchState.selectedTagId)?.name,
            now: now
        )
    }

    // MARK: - Timer Actions

    func setTimerMode(_ mode: TimerMode) {
        guard timerState.status == .idle else { return }
        timerState = TimerEngine.withMode(timerState, mode: mode)
        persistTimer(publish: true)
    }

    func setTimerDurations(focus: Int? = nil, shortBreak: Int? = nil, longBreak: Int? = nil) {
        timerState = TimerEngine.withDurations(timerState, focusMinutes: focus, shortBreakMinutes: shortBreak, longBreakMinutes: longBreak)
        persistTimer(publish: true)
    }

    func selectTimerTask(_ taskId: String?) {
        if let id = taskId, let t = task(by: id) {
            timerState.selectedTaskId = t.id
            timerState.selectedTagId = t.tagId
        } else {
            timerState.selectedTaskId = nil
        }
        timerState.updatedAt = PomodoroDate.toLocalISOString()
        persistTimer(publish: true)
    }

    func selectTimerTag(_ tagId: String) {
        guard tag(by: tagId) != nil else { return }
        timerState.selectedTaskId = nil
        timerState.selectedTagId = tagId
        timerState.updatedAt = PomodoroDate.toLocalISOString()
        persistTimer(publish: true)
    }

    func startOrToggleTimer() {
        switch timerState.status {
        case .idle:
            timerState = TimerEngine.start(timerState)
            persistTimer(publish: true)
        case .running:
            timerState = TimerEngine.pause(timerState)
            persistTimer(publish: true)
        case .paused:
            timerState = TimerEngine.resume(timerState)
            persistTimer(publish: true)
        }
    }

    func startFocusOnTask(_ taskId: String) {
        if timerState.status != .idle {
            timerState = TimerEngine.reset(timerState)
        }
        timerState = TimerEngine.withMode(timerState, mode: .focus)
        if let t = task(by: taskId) {
            timerState.selectedTaskId = t.id
            timerState.selectedTagId = t.tagId
        }
        timerState = TimerEngine.start(timerState)
        persistTimer(publish: true)
        postToast("Fokus gestartet: \(task(by: taskId)?.title ?? "Freie Session")")
    }

    func extendTimer(minutes: Int = 5) {
        guard timerState.status != .idle, minutes > 0 else { return }
        timerState = TimerEngine.extend(timerState, seconds: minutes * 60)
        persistTimer(publish: true)
        postToast("+\(minutes) Min. verlängert")
    }

    func resetTimer() {
        timerState = TimerEngine.reset(timerState)
        persistTimer(publish: true)
    }

    func finishTimerNow(saveFocus: Bool = true) {
        guard timerState.status != .idle else { return }
        let before = timerState
        let now = Date()
        timerState = TimerEngine.finishNow(before, now: now)
        persistTimer(publish: true)

        guard before.activeMode == .focus, saveFocus else { return }
        if let session = TimerEngine.buildFocusSession(from: before, task: task(by: before.selectedTaskId), endedAt: now) {
            recordCompletedSession(session, prefix: "Gespeichert")
        } else {
            postToast("Unter 30 Sekunden Fokus – nichts gespeichert")
        }
    }

    private func completeTimerIfExpired() {
        let before = timerState
        let isRemoteOwned = liveSync.isRemoteOwned
        let result = TimerEngine.complete(before, autoSwitchToBreaks: settings.autoSwitchToBreaks)
        timerState = result.nextState
        persistTimer(publish: !isRemoteOwned)

        NotificationService.shared.notifyTimerFinished(mode: result.completedMode, preferences: settings.notifications)

        if isRemoteOwned {
            postToast(result.completedMode == .focus ? "Fokus geschafft (auf anderem Gerät gespeichert)" : "Pause vorbei")
            return
        }

        if result.completedMode == .focus {
            let endDate = PomodoroDate.parseISO(result.completedAt) ?? Date()
            if let session = TimerEngine.buildFocusSession(from: before, task: task(by: before.selectedTaskId), endedAt: endDate) {
                recordCompletedSession(session, prefix: "Fokus geschafft")
            }
        } else {
            postToast("Pause vorbei – bereit für die nächste Runde")
        }
    }

    private func applyRemoteTimerState(_ remote: SharedTimerState) {
        timerState.activeMode = remote.activeMode
        timerState.status = remote.status
        timerState.sessionStartedAt = remote.sessionStartedAt
        timerState.startedAt = remote.startedAt
        timerState.expectedEndAt = remote.expectedEndAt
        timerState.pausedRemainingSeconds = remote.pausedRemainingSeconds
        timerState.extraSeconds = remote.extraSeconds
        timerState.selectedTaskId = task(by: remote.selectedTaskId)?.id
        timerState.selectedTagId = tag(by: remote.selectedTagId)?.id ?? PomodoroConstants.generalTagID
        timerState.completedFocusCountInCycle = remote.completedFocusCountInCycle
        timerState.focusMinutes = remote.focusMinutes
        timerState.shortBreakMinutes = remote.shortBreakMinutes
        timerState.longBreakMinutes = remote.longBreakMinutes
        timerState.updatedAt = PomodoroDate.toLocalISOString()
        persistTimer(publish: false)
    }

    private func persistTimer(publish: Bool) {
        try? db.saveTimerState(timerState)
        if publish { liveSync.publishTimer(timerState) }
        postDataChanged()
    }

    // MARK: - Stopwatch Actions

    func startStopwatch() {
        guard stopwatchState.status == .idle else { return }
        stopwatchState = StopwatchEngine.start(stopwatchState)
        persistStopwatch(publish: true)
    }

    func switchStopwatchPhase() {
        guard stopwatchState.status == .running else { return }
        stopwatchState = StopwatchEngine.switchPhase(stopwatchState)
        persistStopwatch(publish: true)
    }

    func stopStopwatch() {
        guard stopwatchState.status == .running else { return }
        let before = stopwatchState
        let result = StopwatchEngine.stop(before, task: task(by: before.selectedTaskId))
        stopwatchState = result.nextState
        persistStopwatch(publish: true)

        if let session = result.session {
            recordCompletedSession(session, prefix: "Stoppuhr gespeichert")
        } else {
            postToast("Unter 30 Sekunden Fokus – nichts gespeichert")
        }
    }

    func selectStopwatchTask(_ taskId: String?) {
        if let id = taskId, let t = task(by: id) {
            stopwatchState.selectedTaskId = t.id
            stopwatchState.selectedTagId = t.tagId
        } else {
            stopwatchState.selectedTaskId = nil
        }
        persistStopwatch(publish: true)
    }

    func selectStopwatchTag(_ tagId: String) {
        guard tag(by: tagId) != nil else { return }
        stopwatchState.selectedTaskId = nil
        stopwatchState.selectedTagId = tagId
        persistStopwatch(publish: true)
    }

    private func applyRemoteStopwatchState(_ remote: SharedStopwatchState) {
        stopwatchState.status = remote.status
        stopwatchState.phase = remote.phase
        stopwatchState.sessionStartedAt = remote.sessionStartedAt
        stopwatchState.phaseStartedAt = remote.phaseStartedAt
        stopwatchState.activeElapsedSeconds = remote.activeElapsedSeconds
        stopwatchState.breakElapsedSeconds = remote.breakElapsedSeconds
        stopwatchState.selectedTaskId = task(by: remote.selectedTaskId)?.id
        stopwatchState.selectedTagId = tag(by: remote.selectedTagId)?.id ?? PomodoroConstants.generalTagID
        persistStopwatch(publish: false)
    }

    private func persistStopwatch(publish: Bool) {
        try? db.saveStopwatchState(stopwatchState)
        if publish { liveSync.publishStopwatch(stopwatchState) }
        postDataChanged()
    }

    // MARK: - Sessions

    private func recordCompletedSession(_ session: Session, prefix: String) {
        let beforeToday = todayFocusMinutes()
        try? db.saveSession(session)
        reloadAllFromDB()
        postToast("\(prefix): \(session.title) (\(PomodoroDate.formatMinutesLong(session.durationMinutes)))")

        let goalHours = settings.notifications.dailyFocusGoalHours
        let reachedGoal = goalHours.flatMap { hours -> Double? in
            let targetMin = Int((hours * 60).rounded())
            return (beforeToday < targetMin && beforeToday + session.durationMinutes >= targetMin) ? hours : nil
        }

        if let hours = reachedGoal {
            let todayKey = PomodoroDate.todayDateKey()
            if settings.dailyFocusGoalNotifiedDate != todayKey {
                NotificationService.shared.notifyDailyGoalReached(targetHours: hours)
                settings.dailyFocusGoalNotifiedDate = todayKey
                try? db.saveSettings(settings)
            }
        }

        enqueueAndPush(entityType: "session", entityId: session.id, endpoint: "/push/session", payload: PushSessionPayload(session: session)) { [weak self] ok in
            guard let self = self, ok else { return }
            try? self.db.updateSessionSyncStatus(id: session.id, status: .synced)
            if reachedGoal != nil && self.settings.notifications.triggerLaMetricOnDailyGoal {
                let todayKey = PomodoroDate.todayDateKey()
                if self.settings.dailyFocusGoalHookDate != todayKey, !self.isDemoMode, let uid = self.userId, !uid.isEmpty {
                    self.api.triggerLaMetric(baseURL: self.settings.backendUrl, userId: uid) { res in
                        if case .success = res {
                            DispatchQueue.main.async {
                                self.settings.dailyFocusGoalHookDate = todayKey
                                try? self.db.saveSettings(self.settings)
                            }
                        }
                    }
                }
            }
            DispatchQueue.main.async { self.reloadAllFromDB() }
        }
    }

    func createManualSession(title: String, date: String, start: Date, end: Date, tagId: String) {
        let nowISO = PomodoroDate.toLocalISOString()
        let mins = max(1, SessionInputValidator.rangeMinutes(start: start, end: end))
        let session = Session(
            id: UUID().uuidString.lowercased(),
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            date: date,
            startTime: PomodoroDate.toLocalISOString(start),
            endTime: PomodoroDate.toLocalISOString(end),
            durationMinutes: mins,
            taskId: nil,
            tagId: tagId,
            syncStatus: .pending,
            createdAt: nowISO,
            updatedAt: nowISO
        )
        recordCompletedSession(session, prefix: "Nachgetragen")
    }

    func updateSession(_ session: Session, result: SessionEditResult, tagId: String) {
        var updated = session
        updated.title = result.title
        updated.date = result.date
        updated.startTime = result.startTime
        updated.endTime = result.endTime
        updated.durationMinutes = result.durationMinutes
        updated.tagId = tagId
        updated.syncStatus = .pending
        updated.updatedAt = PomodoroDate.toLocalISOString()
        try? db.saveSession(updated)
        reloadAllFromDB()
        enqueueAndPush(entityType: "session", entityId: updated.id, endpoint: "/push/session", payload: PushSessionPayload(session: updated))
        postToast("Session aktualisiert")
    }

    func softDeleteSession(_ session: Session) {
        let iso = PomodoroDate.toLocalISOString()
        var deleted = session
        deleted.isDeleted = true
        deleted.deletedAt = iso
        deleted.updatedAt = iso
        deleted.syncStatus = .pending
        try? db.saveSession(deleted)
        reloadAllFromDB()
        enqueueAndPush(entityType: "session", entityId: deleted.id, endpoint: "/push/session", payload: PushSessionPayload(session: deleted))
        postToast("Session in Papierkorb verschoben")
    }

    func restoreSession(_ session: Session) {
        let iso = PomodoroDate.toLocalISOString()
        var restored = session
        restored.isDeleted = false
        restored.deletedAt = nil
        restored.updatedAt = iso
        restored.syncStatus = .pending
        try? db.saveSession(restored)
        reloadAllFromDB()
        enqueueAndPush(entityType: "session", entityId: restored.id, endpoint: "/push/session", payload: PushSessionPayload(session: restored))
        postToast("Session wiederhergestellt")
    }

    // MARK: - Tasks

    @discardableResult
    func createTask(title: String, date: String?, tagId: String, recurrenceType: TaskRecurrenceType = .none, recurrenceDays: [Int] = []) -> PomodoroTask? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let iso = PomodoroDate.toLocalISOString()
        let norm = TaskRecurrence.normalize(type: recurrenceType.rawValue, days: recurrenceDays)
        let effectiveDate = norm.recurrenceType == .weekly ? (date ?? PomodoroDate.todayDateKey()) : date
        let task = PomodoroTask(
            id: UUID().uuidString.lowercased(),
            title: trimmed,
            date: effectiveDate,
            tagId: tag(by: tagId) != nil ? tagId : PomodoroConstants.generalTagID,
            isCompleted: false,
            completedAt: nil,
            recurrenceType: norm.recurrenceType,
            recurrenceDays: norm.recurrenceDays,
            createdAt: iso,
            updatedAt: iso
        )
        try? db.saveTask(task)
        reloadAllFromDB()
        enqueueAndPush(entityType: "task", entityId: task.id, endpoint: "/push/task", payload: PushTaskPayload(task: task))
        return task
    }

    func updateTask(_ task: PomodoroTask) {
        var updated = task
        updated.updatedAt = PomodoroDate.toLocalISOString()
        try? db.saveTask(updated)
        reloadAllFromDB()
        enqueueAndPush(entityType: "task", entityId: updated.id, endpoint: "/push/task", payload: PushTaskPayload(task: updated))
    }

    func toggleTaskCompletion(_ task: PomodoroTask, on dateKey: String? = nil) {
        if TaskRecurrence.isRecurring(task) {
            let key = dateKey ?? PomodoroDate.todayDateKey()
            let lookup = TaskRecurrence.completionLookup(occurrenceCompletions)
            let nowDone = !TaskRecurrence.isCompleted(task, on: key, lookup: lookup)
            try? db.setOccurrenceCompletion(taskId: task.id, dateKey: key, isCompleted: nowDone)
            reloadAllFromDB()
            return
        }
        var updated = task
        let iso = PomodoroDate.toLocalISOString()
        updated.isCompleted.toggle()
        updated.completedAt = updated.isCompleted ? iso : nil
        updated.updatedAt = iso
        try? db.saveTask(updated)
        reloadAllFromDB()
        enqueueAndPush(entityType: "task", entityId: updated.id, endpoint: "/push/task", payload: PushTaskPayload(task: updated))
    }

    func deleteTask(_ task: PomodoroTask) {
        let res = (try? db.deleteTask(id: task.id)) ?? DeleteTaskResult(affectedSessionIds: [])
        reloadAllFromDB()
        for sid in res.affectedSessionIds {
            if let s = sessions.first(where: { $0.id == sid }) {
                enqueueAndPush(entityType: "session", entityId: s.id, endpoint: "/push/session", payload: PushSessionPayload(session: s))
            }
        }
        enqueueAndPush(entityType: "task", entityId: task.id, endpoint: "/push/task", payload: DeleteTombstonePayload(id: task.id))
        postToast("Aufgabe gelöscht")
    }

    // MARK: - Tags & Tag Groups

    func createTag(name: String, color: String, groupId: String?) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let iso = PomodoroDate.toLocalISOString()
        let tag = Tag(
            id: UUID().uuidString.lowercased(),
            name: trimmed,
            color: color,
            groupId: groupId ?? PomodoroConstants.generalTagGroupID,
            createdAt: iso,
            updatedAt: iso
        )
        try? db.saveTag(tag)
        reloadAllFromDB()
        enqueueAndPush(entityType: "tag", entityId: tag.id, endpoint: "/push/tag", payload: PushTagPayload(tag: tag))
        postToast("Tag „\(trimmed)“ erstellt")
    }

    func updateTag(_ tag: Tag) {
        var updated = tag
        updated.updatedAt = PomodoroDate.toLocalISOString()
        try? db.saveTag(updated)
        reloadAllFromDB()
        enqueueAndPush(entityType: "tag", entityId: updated.id, endpoint: "/push/tag", payload: PushTagPayload(tag: updated))
    }

    func deleteTag(_ tag: Tag) {
        guard tag.id != PomodoroConstants.generalTagID else {
            postToast("„Allgemein“ kann nicht gelöscht werden.", isError: true)
            return
        }
        do {
            let res = try db.deleteTag(id: tag.id)
            reloadAllFromDB()
            for tid in res.reassignedTaskIds {
                if let t = tasks.first(where: { $0.id == tid }) {
                    enqueueAndPush(entityType: "task", entityId: t.id, endpoint: "/push/task", payload: PushTaskPayload(task: t))
                }
            }
            for sid in res.reassignedSessionIds {
                if let s = sessions.first(where: { $0.id == sid }) {
                    enqueueAndPush(entityType: "session", entityId: s.id, endpoint: "/push/session", payload: PushSessionPayload(session: s))
                }
            }
            enqueueAndPush(entityType: "tag", entityId: tag.id, endpoint: "/push/tag", payload: DeleteTombstonePayload(id: tag.id))
            postToast("Tag gelöscht (Einträge auf Allgemein umgestellt)")
        } catch {
            postToast(error.localizedDescription, isError: true)
        }
    }

    func createTagGroup(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let iso = PomodoroDate.toLocalISOString()
        let group = TagGroup(id: UUID().uuidString.lowercased(), name: trimmed, createdAt: iso, updatedAt: iso)
        try? db.saveTagGroup(group)
        reloadAllFromDB()
        enqueueAndPush(entityType: "tagGroup", entityId: group.id, endpoint: "/push/tag-group", payload: PushTagGroupPayload(group: group))
        postToast("Projekt „\(trimmed)“ erstellt")
    }

    func toggleTagGroupCompleted(_ group: TagGroup) {
        guard group.id != PomodoroConstants.generalTagGroupID else { return }
        let iso = PomodoroDate.toLocalISOString()
        var updated = group
        updated.isCompleted.toggle()
        updated.completedAt = updated.isCompleted ? iso : nil
        updated.updatedAt = iso
        try? db.saveTagGroup(updated)
        enqueueAndPush(entityType: "tagGroup", entityId: updated.id, endpoint: "/push/tag-group", payload: PushTagGroupPayload(group: updated))

        // Cascade to member tags (matching API_REQUESTS.md §2.2)
        for var tag in tags where tag.groupId == group.id && !tag.isDeleted {
            tag.isCompleted = updated.isCompleted
            tag.completedAt = updated.isCompleted ? iso : nil
            tag.updatedAt = iso
            try? db.saveTag(tag)
            enqueueAndPush(entityType: "tag", entityId: tag.id, endpoint: "/push/tag", payload: PushTagPayload(tag: tag))
        }
        reloadAllFromDB()
    }

    // MARK: - Settings & Identity

    func updateSettings(_ mutate: (inout AppSettings) -> Void) {
        let oldTheme = settings.theme
        let oldGlass = settings.glassEffectsEnabled
        let oldShowMenuBar = settings.showMenuBarItem
        let oldMenuBarMode = settings.menuBarDisplayMode
        let oldDockBadge = settings.dockBadgeMode
        let oldHideDock = settings.hideDockIconWhenClosed
        let oldHotkeys = settings.globalHotkeysEnabled

        mutate(&settings)
        try? db.saveSettings(settings)

        if oldTheme != settings.theme || oldGlass != settings.glassEffectsEnabled {
            NotificationCenter.default.post(name: .pomodoroThemeDidChange, object: self)
        }
        if oldShowMenuBar != settings.showMenuBarItem
            || oldMenuBarMode != settings.menuBarDisplayMode
            || oldDockBadge != settings.dockBadgeMode
            || oldHideDock != settings.hideDockIconWhenClosed
            || oldHotkeys != settings.globalHotkeysEnabled {
            NotificationCenter.default.post(name: .pomodoroTaskbarSettingDidChange, object: self)
        }
        postDataChanged()
    }

    func setUserId(_ raw: String) -> Result<String, Error> {
        do {
            let normalized = try PomodoroDate.validateAndNormalizeUserId(raw)
            if !isDemoMode {
                _ = keychain.saveUserId(normalized)
            }
            userId = normalized
            postDataChanged()
            postToast("Benutzer-ID gespeichert")
            return .success(normalized)
        } catch {
            return .failure(error)
        }
    }

    func generateNewUserId() -> String {
        let uuid = UUID().uuidString.lowercased()
        _ = setUserId(uuid)
        return uuid
    }

    // MARK: - Sync Queue & Downsync

    private func enqueueAndPush<T: Encodable>(
        entityType: String,
        entityId: String,
        endpoint: String,
        payload: T,
        completion: ((Bool) -> Void)? = nil
    ) {
        guard !isDemoMode else {
            completion?(true)
            return
        }
        guard let data = try? encoder.encode(payload), let json = String(data: data, encoding: .utf8) else {
            completion?(false)
            return
        }
        let iso = PomodoroDate.toLocalISOString()
        let item = SyncQueueItem(
            id: UUID().uuidString.lowercased(),
            entityType: entityType,
            entityId: entityId,
            endpoint: endpoint,
            method: "POST",
            payloadJson: json,
            status: .pending,
            createdAt: iso,
            updatedAt: iso
        )
        try? db.enqueueSyncItem(item)
        syncQueue = (try? db.listSyncQueue()) ?? syncQueue
        flushSyncQueue(completion: completion)
    }

    func flushSyncQueue(completion: ((Bool) -> Void)? = nil) {
        guard !isDemoMode else { completion?(true); return }
        guard let uid = userId, !uid.isEmpty else {
            completion?(false)
            return
        }
        guard !isFlushingQueue else { completion?(false); return }
        let items = (try? db.listSyncQueue(onlyUnsynced: true)) ?? []
        guard !items.isEmpty else { completion?(true); return }

        isFlushingQueue = true
        processQueueItem(items: items, index: 0, userId: uid, allSucceeded: true) { [weak self] ok in
            DispatchQueue.main.async {
                self?.isFlushingQueue = false
                self?.syncQueue = (try? self?.db.listSyncQueue()) ?? []
                self?.postDataChanged()
                completion?(ok)
            }
        }
    }

    private func processQueueItem(
        items: [SyncQueueItem],
        index: Int,
        userId: String,
        allSucceeded: Bool,
        completion: @escaping (Bool) -> Void
    ) {
        guard index < items.count else {
            completion(allSucceeded)
            return
        }
        var item = items[index]
        api.postRawJSON(baseURL: settings.backendUrl, userId: userId, endpoint: item.endpoint, jsonString: item.payloadJson) { [weak self] result in
            guard let self = self else { return }
            item.updatedAt = PomodoroDate.toLocalISOString()
            switch result {
            case .success:
                item.status = .synced
                item.errorMessage = nil
                try? self.db.enqueueSyncItem(item)
                if item.entityType == "session" {
                    try? self.db.updateSessionSyncStatus(id: item.entityId, status: .synced)
                }
                self.processQueueItem(items: items, index: index + 1, userId: userId, allSucceeded: allSucceeded, completion: completion)
            case .failure(let err):
                item.status = .failed
                item.errorMessage = err.localizedDescription
                item.retryCount += 1
                try? self.db.enqueueSyncItem(item)
                self.processQueueItem(items: items, index: index + 1, userId: userId, allSucceeded: false, completion: completion)
            }
        }
    }

    func syncNow(silent: Bool = false) {
        if isDemoMode {
            if !silent { postToast("Im Demo-Modus werden keine Serverdaten übertragen.") }
            return
        }
        guard let uid = userId, !uid.isEmpty else {
            lastSyncError = "Keine Benutzer-ID eingerichtet."
            if !silent { postToast("Bitte zuerst Benutzer-ID unter Einstellungen › Verbindung eintragen.", isError: true) }
            postDataChanged()
            return
        }
        guard !isSyncingNow else { return }
        isSyncingNow = true
        lastSyncError = nil
        postDataChanged()

        flushSyncQueue { [weak self] _ in
            guard let self = self else { return }
            self.api.fetchEntries(baseURL: self.settings.backendUrl, userId: uid) { result in
                DispatchQueue.main.async {
                    self.isSyncingNow = false
                    switch result {
                    case .success(let entries):
                        do {
                            try self.db.applyDownsyncEntries(entries)
                            self.lastSyncDate = Date()
                            self.lastSyncError = nil
                            self.reloadAllFromDB()
                            if !silent { self.postToast("Synchronisation abgeschlossen") }
                        } catch {
                            self.lastSyncError = error.localizedDescription
                            if !silent { self.postToast("Fehler beim Übernehmen: \(error.localizedDescription)", isError: true) }
                            self.postDataChanged()
                        }
                    case .failure(let err):
                        self.lastSyncError = err.localizedDescription
                        if !silent { self.postToast(err.localizedDescription, isError: true) }
                        self.postDataChanged()
                    }
                }
            }
        }
    }

    func clearSyncedQueue() {
        try? db.clearSyncedQueueItems()
        reloadAllFromDB()
    }

    // MARK: - Notifications Helpers

    func postToast(_ text: String, isError: Bool = false) {
        NotificationCenter.default.post(name: .pomodoroToastDidPost, object: self, userInfo: ["toast": ToastMessage(text: text, isError: isError)])
    }

    private func postDataChanged() {
        NotificationCenter.default.post(name: .pomodoroDataDidChange, object: self)
    }
}
