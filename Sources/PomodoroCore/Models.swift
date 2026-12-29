import Foundation

public enum PomodoroConstants {
    public static let defaultBackendURL = "http://localhost:3000"
    public static let generalTagID = "00000000-0000-4000-8000-000000000001"
    public static let generalTagName = "Allgemein"
    public static let generalTagColor = "#5EA2FF"
    public static let generalTagGroupID = "00000000-0000-4000-8000-000000000002"
    public static let generalTagGroupName = "Allgemein"
    public static let freeSessionTitle = "Freie Session"
    public static let focusCycleLength = 4
    public static let defaultFocusMinutes = 25
    public static let defaultShortBreakMinutes = 5
    public static let defaultLongBreakMinutes = 15
    public static let maxTimerMinutes = 180
    public static let minRecordedSeconds = 30
    public static let dailyFocusGoalMaxHours: Double = 10.0
    public static let dailyFocusGoalStepHours: Double = 0.5
    public static let liveTimerPollInterval: TimeInterval = 3.0
    public static let bundleIdentifier = "de.cvl.pomodoro-mac"
}

// MARK: - Theme & Display Options

public enum PomodoroThemeName: String, CaseIterable, Codable, Equatable {
    case nebel
    case graphit
    case schwarz
    case glut
    case wald

    public var label: String {
        switch self {
        case .nebel: return "Nebel"
        case .graphit: return "Graphit"
        case .schwarz: return "Schwarz"
        case .glut: return "Glut"
        case .wald: return "Wald"
        }
    }

    public var isDark: Bool {
        self != .nebel
    }
}

public enum MenuBarDisplayMode: String, CaseIterable, Codable, Equatable {
    case compact
    case withContext
    case withDailyGoal
    case iconOnly

    public var label: String {
        switch self {
        case .compact: return "Kompakt (Symbol + Zeit)"
        case .withContext: return "Mit Aufgabe / Tag"
        case .withDailyGoal: return "Mit Tagesfokuszeit"
        case .iconOnly: return "Nur Symbol"
        }
    }
}

public enum DockBadgeMode: String, CaseIterable, Codable, Equatable {
    case remainingTime
    case todayFocus
    case off

    public var label: String {
        switch self {
        case .remainingTime: return "Laufende Zeit"
        case .todayFocus: return "Heutige Fokuszeit"
        case .off: return "Aus"
        }
    }
}

public struct RGBColor: Equatable, Hashable {
    public let r: Double
    public let g: Double
    public let b: Double
    public let a: Double

    public init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    public init(hex: UInt32, alpha: Double = 1.0) {
        self.init(
            r: Double((hex >> 16) & 0xFF) / 255.0,
            g: Double((hex >> 8) & 0xFF) / 255.0,
            b: Double(hex & 0xFF) / 255.0,
            a: alpha
        )
    }

    public static func fromHexString(_ value: String) -> RGBColor? {
        let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let intVal = UInt32(cleaned, radix: 16) else { return nil }
        return RGBColor(hex: intVal)
    }
}

// MARK: - Domain Entities

public struct TagGroup: Codable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var isCompleted: Bool
    public var completedAt: String?
    public var createdAt: String
    public var updatedAt: String
    public var isDeleted: Bool
    public var deletedAt: String?

    public init(
        id: String,
        name: String,
        isCompleted: Bool = false,
        completedAt: String? = nil,
        createdAt: String,
        updatedAt: String,
        isDeleted: Bool = false,
        deletedAt: String? = nil
    ) {
        self.id = id
        self.name = name
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isDeleted = isDeleted
        self.deletedAt = deletedAt
    }
}

public struct Tag: Codable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var color: String
    public var groupId: String?
    public var isCompleted: Bool
    public var completedAt: String?
    public var createdAt: String
    public var updatedAt: String
    public var isDeleted: Bool
    public var deletedAt: String?

    public init(
        id: String,
        name: String,
        color: String,
        groupId: String? = PomodoroConstants.generalTagGroupID,
        isCompleted: Bool = false,
        completedAt: String? = nil,
        createdAt: String,
        updatedAt: String,
        isDeleted: Bool = false,
        deletedAt: String? = nil
    ) {
        self.id = id
        self.name = name
        self.color = color
        self.groupId = groupId
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isDeleted = isDeleted
        self.deletedAt = deletedAt
    }
}

public enum TaskRecurrenceType: String, Codable, Equatable {
    case none
    case weekly
}

public struct PomodoroTask: Codable, Equatable, Identifiable {
    public var id: String
    public var title: String
    public var date: String?
    public var tagId: String
    public var isCompleted: Bool
    public var completedAt: String?
    public var recurrenceType: TaskRecurrenceType
    /// 0 = So, 1 = Mo, 2 = Di, 3 = Mi, 4 = Do, 5 = Fr, 6 = Sa
    public var recurrenceDays: [Int]
    public var createdAt: String
    public var updatedAt: String
    public var isDeleted: Bool
    public var deletedAt: String?

    public init(
        id: String,
        title: String,
        date: String? = nil,
        tagId: String = PomodoroConstants.generalTagID,
        isCompleted: Bool = false,
        completedAt: String? = nil,
        recurrenceType: TaskRecurrenceType = .none,
        recurrenceDays: [Int] = [],
        createdAt: String,
        updatedAt: String,
        isDeleted: Bool = false,
        deletedAt: String? = nil
    ) {
        self.id = id
        self.title = title
        self.date = date
        self.tagId = tagId
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.recurrenceType = recurrenceType
        self.recurrenceDays = recurrenceDays
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isDeleted = isDeleted
        self.deletedAt = deletedAt
    }
}

public struct TaskOccurrenceCompletion: Codable, Equatable {
    public var taskId: String
    public var date: String
    public var completedAt: String
    public var createdAt: String
    public var updatedAt: String

    public init(taskId: String, date: String, completedAt: String, createdAt: String, updatedAt: String) {
        self.taskId = taskId
        self.date = date
        self.completedAt = completedAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct ResolvedTaskOccurrence: Equatable {
    public let key: String
    public let task: PomodoroTask
    public let occurrenceDate: String
    public let isCompleted: Bool
    public let completedAt: String?

    public init(key: String, task: PomodoroTask, occurrenceDate: String, isCompleted: Bool, completedAt: String?) {
        self.key = key
        self.task = task
        self.occurrenceDate = occurrenceDate
        self.isCompleted = isCompleted
        self.completedAt = completedAt
    }
}

public enum SyncStatus: String, Codable, Equatable {
    case pending
    case synced
    case failed
}

public struct Session: Codable, Equatable, Identifiable {
    public var id: String
    public var title: String
    public var date: String
    public var startTime: String
    public var endTime: String
    public var durationMinutes: Int
    public var taskId: String?
    public var tagId: String
    public var syncStatus: SyncStatus
    public var createdAt: String
    public var updatedAt: String
    public var isDeleted: Bool
    public var deletedAt: String?

    public init(
        id: String,
        title: String,
        date: String,
        startTime: String,
        endTime: String,
        durationMinutes: Int,
        taskId: String? = nil,
        tagId: String = PomodoroConstants.generalTagID,
        syncStatus: SyncStatus = .pending,
        createdAt: String,
        updatedAt: String,
        isDeleted: Bool = false,
        deletedAt: String? = nil
    ) {
        self.id = id
        self.title = title
        self.date = date
        self.startTime = startTime
        self.endTime = endTime
        self.durationMinutes = durationMinutes
        self.taskId = taskId
        self.tagId = tagId
        self.syncStatus = syncStatus
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isDeleted = isDeleted
        self.deletedAt = deletedAt
    }
}

public struct SyncQueueItem: Codable, Equatable, Identifiable {
    public var id: String
    public var entityType: String
    public var entityId: String
    public var endpoint: String
    public var method: String
    public var payloadJson: String
    public var status: SyncStatus
    public var errorMessage: String?
    public var retryCount: Int
    public var createdAt: String
    public var updatedAt: String

    public init(
        id: String,
        entityType: String,
        entityId: String,
        endpoint: String,
        method: String = "POST",
        payloadJson: String,
        status: SyncStatus = .pending,
        errorMessage: String? = nil,
        retryCount: Int = 0,
        createdAt: String,
        updatedAt: String
    ) {
        self.id = id
        self.entityType = entityType
        self.entityId = entityId
        self.endpoint = endpoint
        self.method = method
        self.payloadJson = payloadJson
        self.status = status
        self.errorMessage = errorMessage
        self.retryCount = retryCount
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

// MARK: - Timer & Stopwatch Models

public enum TimerMode: String, CaseIterable, Codable, Equatable {
    case focus
    case shortBreak
    case longBreak

    public var label: String {
        switch self {
        case .focus: return "Fokus"
        case .shortBreak: return "Kurze Pause"
        case .longBreak: return "Lange Pause"
        }
    }

    public var shortLabel: String {
        switch self {
        case .focus: return "Fokus"
        case .shortBreak: return "Pause"
        case .longBreak: return "Lange Pause"
        }
    }
}

public enum TimerStatus: String, Codable, Equatable {
    case idle
    case running
    case paused
}

public struct TimerStateRecord: Codable, Equatable {
    public var id: String
    public var activeMode: TimerMode
    public var status: TimerStatus
    public var sessionStartedAt: String?
    public var startedAt: String?
    public var expectedEndAt: String?
    public var pausedRemainingSeconds: Int?
    public var extraSeconds: Int
    public var selectedTaskId: String?
    public var selectedTagId: String
    public var completedFocusCountInCycle: Int
    public var focusMinutes: Int
    public var shortBreakMinutes: Int
    public var longBreakMinutes: Int
    public var updatedAt: String

    public init(
        id: String = "default",
        activeMode: TimerMode = .focus,
        status: TimerStatus = .idle,
        sessionStartedAt: String? = nil,
        startedAt: String? = nil,
        expectedEndAt: String? = nil,
        pausedRemainingSeconds: Int? = nil,
        extraSeconds: Int = 0,
        selectedTaskId: String? = nil,
        selectedTagId: String = PomodoroConstants.generalTagID,
        completedFocusCountInCycle: Int = 0,
        focusMinutes: Int = PomodoroConstants.defaultFocusMinutes,
        shortBreakMinutes: Int = PomodoroConstants.defaultShortBreakMinutes,
        longBreakMinutes: Int = PomodoroConstants.defaultLongBreakMinutes,
        updatedAt: String = PomodoroDate.toLocalISOString()
    ) {
        self.id = id
        self.activeMode = activeMode
        self.status = status
        self.sessionStartedAt = sessionStartedAt
        self.startedAt = startedAt
        self.expectedEndAt = expectedEndAt
        self.pausedRemainingSeconds = pausedRemainingSeconds
        self.extraSeconds = extraSeconds
        self.selectedTaskId = selectedTaskId
        self.selectedTagId = selectedTagId
        self.completedFocusCountInCycle = completedFocusCountInCycle
        self.focusMinutes = focusMinutes
        self.shortBreakMinutes = shortBreakMinutes
        self.longBreakMinutes = longBreakMinutes
        self.updatedAt = updatedAt
    }
}

public struct TimerCompletionResult: Equatable {
    public let completedMode: TimerMode
    public let completedAt: String
    public let nextState: TimerStateRecord

    public init(completedMode: TimerMode, completedAt: String, nextState: TimerStateRecord) {
        self.completedMode = completedMode
        self.completedAt = completedAt
        self.nextState = nextState
    }
}

public enum StopwatchStatus: String, Codable, Equatable {
    case idle
    case running
}

public enum StopwatchPhase: String, Codable, Equatable {
    case active
    case `break`

    public var label: String {
        switch self {
        case .active: return "Aktiv"
        case .break: return "Pause"
        }
    }
}

public struct StopwatchStateRecord: Codable, Equatable {
    public var id: String
    public var status: StopwatchStatus
    public var phase: StopwatchPhase
    public var sessionStartedAt: String?
    public var phaseStartedAt: String?
    public var activeElapsedSeconds: Int
    public var breakElapsedSeconds: Int
    public var selectedTaskId: String?
    public var selectedTagId: String

    public init(
        id: String = "default",
        status: StopwatchStatus = .idle,
        phase: StopwatchPhase = .active,
        sessionStartedAt: String? = nil,
        phaseStartedAt: String? = nil,
        activeElapsedSeconds: Int = 0,
        breakElapsedSeconds: Int = 0,
        selectedTaskId: String? = nil,
        selectedTagId: String = PomodoroConstants.generalTagID
    ) {
        self.id = id
        self.status = status
        self.phase = phase
        self.sessionStartedAt = sessionStartedAt
        self.phaseStartedAt = phaseStartedAt
        self.activeElapsedSeconds = activeElapsedSeconds
        self.breakElapsedSeconds = breakElapsedSeconds
        self.selectedTaskId = selectedTaskId
        self.selectedTagId = selectedTagId
    }
}

public struct NotificationPreferences: Codable, Equatable {
    public var notifyOnFocusEnd: Bool
    public var notifyOnBreakEnd: Bool
    public var playSoundOnEnd: Bool
    public var dailyFocusGoalHours: Double?
    public var triggerLaMetricOnDailyGoal: Bool

    public init(
        notifyOnFocusEnd: Bool = true,
        notifyOnBreakEnd: Bool = true,
        playSoundOnEnd: Bool = true,
        dailyFocusGoalHours: Double? = nil,
        triggerLaMetricOnDailyGoal: Bool = true
    ) {
        self.notifyOnFocusEnd = notifyOnFocusEnd
        self.notifyOnBreakEnd = notifyOnBreakEnd
        self.playSoundOnEnd = playSoundOnEnd
        self.dailyFocusGoalHours = dailyFocusGoalHours
        self.triggerLaMetricOnDailyGoal = triggerLaMetricOnDailyGoal
    }
}

public struct AppSettings: Equatable {
    public var backendUrl: String
    public var theme: PomodoroThemeName
    public var glassEffectsEnabled: Bool
    public var autoSwitchToBreaks: Bool
    public var liveTimerSyncEnabled: Bool
    public var showMenuBarItem: Bool
    public var menuBarDisplayMode: MenuBarDisplayMode
    public var dockBadgeMode: DockBadgeMode
    public var hideDockIconWhenClosed: Bool
    public var globalHotkeysEnabled: Bool
    public var notifications: NotificationPreferences
    public var dailyFocusGoalNotifiedDate: String?
    public var dailyFocusGoalHookDate: String?

    public init(
        backendUrl: String = PomodoroConstants.defaultBackendURL,
        theme: PomodoroThemeName = .nebel,
        glassEffectsEnabled: Bool = true,
        autoSwitchToBreaks: Bool = true,
        liveTimerSyncEnabled: Bool = false,
        showMenuBarItem: Bool = true,
        menuBarDisplayMode: MenuBarDisplayMode = .withContext,
        dockBadgeMode: DockBadgeMode = .remainingTime,
        hideDockIconWhenClosed: Bool = false,
        globalHotkeysEnabled: Bool = true,
        notifications: NotificationPreferences = NotificationPreferences(),
        dailyFocusGoalNotifiedDate: String? = nil,
        dailyFocusGoalHookDate: String? = nil
    ) {
        self.backendUrl = backendUrl
        self.theme = theme
        self.glassEffectsEnabled = glassEffectsEnabled
        self.autoSwitchToBreaks = autoSwitchToBreaks
        self.liveTimerSyncEnabled = liveTimerSyncEnabled
        self.showMenuBarItem = showMenuBarItem
        self.menuBarDisplayMode = menuBarDisplayMode
        self.dockBadgeMode = dockBadgeMode
        self.hideDockIconWhenClosed = hideDockIconWhenClosed
        self.globalHotkeysEnabled = globalHotkeysEnabled
        self.notifications = notifications
        self.dailyFocusGoalNotifiedDate = dailyFocusGoalNotifiedDate
        self.dailyFocusGoalHookDate = dailyFocusGoalHookDate
    }
}

// MARK: - API Payloads & Sync DTOs

public struct EntriesTagGroup: Codable, Equatable {
    public var id: String
    public var name: String
    public var isCompleted: Bool?
    public var completedAt: String?
    public var createdAt: String
    public var updatedAt: String
    public var isDeleted: Bool?
    public var deletedAt: String?
}

public struct EntriesTag: Codable, Equatable {
    public var id: String
    public var name: String
    public var color: String
    public var groupId: String?
    public var isCompleted: Bool?
    public var completedAt: String?
    public var createdAt: String
    public var updatedAt: String
    public var isDeleted: Bool?
    public var deletedAt: String?
}

public struct EntriesTask: Codable, Equatable {
    public var id: String
    public var title: String
    public var date: String?
    public var tagId: String
    public var isCompleted: Bool
    public var recurrenceType: String?
    public var recurrenceDays: [Int]?
    public var createdAt: String
    public var updatedAt: String
    public var isDeleted: Bool?
    public var deletedAt: String?
}

public struct EntriesSession: Codable, Equatable {
    public var id: String
    public var title: String
    public var date: String
    public var startTime: String
    public var endTime: String
    public var durationMinutes: Int
    public var taskId: String?
    public var tagId: String
    public var createdAt: String
    public var updatedAt: String
    public var isDeleted: Bool?
    public var deletedAt: String?
}

public struct EntriesResponse: Codable, Equatable {
    public var tagGroups: [EntriesTagGroup]?
    public var tags: [EntriesTag]
    public var tasks: [EntriesTask]
    public var sessions: [EntriesSession]

    public init(
        tagGroups: [EntriesTagGroup]? = [],
        tags: [EntriesTag] = [],
        tasks: [EntriesTask] = [],
        sessions: [EntriesSession] = []
    ) {
        self.tagGroups = tagGroups
        self.tags = tags
        self.tasks = tasks
        self.sessions = sessions
    }
}

public struct PushTagGroupPayload: Codable, Equatable {
    public var id: String
    public var name: String
    public var isCompleted: Bool
    public var completedAt: String?
    public var createdAt: String
    public var updatedAt: String
    public var isDeleted: Bool
    public var deletedAt: String?

    public init(group: TagGroup) {
        self.id = group.id
        self.name = group.name
        self.isCompleted = group.isCompleted
        self.completedAt = group.completedAt
        self.createdAt = group.createdAt
        self.updatedAt = group.updatedAt
        self.isDeleted = group.isDeleted
        self.deletedAt = group.deletedAt
    }
}

public struct PushTagPayload: Codable, Equatable {
    public var id: String
    public var name: String
    public var color: String
    public var groupId: String?
    public var isCompleted: Bool
    public var completedAt: String?
    public var createdAt: String
    public var updatedAt: String
    public var isDeleted: Bool
    public var deletedAt: String?

    public init(tag: Tag) {
        self.id = tag.id
        self.name = tag.name
        self.color = tag.color
        self.groupId = tag.groupId
        self.isCompleted = tag.isCompleted
        self.completedAt = tag.completedAt
        self.createdAt = tag.createdAt
        self.updatedAt = tag.updatedAt
        self.isDeleted = tag.isDeleted
        self.deletedAt = tag.deletedAt
    }
}

public struct PushTaskPayload: Codable, Equatable {
    public var id: String
    public var title: String
    public var date: String?
    public var tagId: String
    public var isCompleted: Bool
    public var recurrenceType: TaskRecurrenceType
    public var recurrenceDays: [Int]
    public var createdAt: String
    public var updatedAt: String
    public var isDeleted: Bool
    public var deletedAt: String?

    public init(task: PomodoroTask) {
        self.id = task.id
        self.title = task.title
        self.date = task.date
        self.tagId = task.tagId
        self.isCompleted = task.isCompleted
        self.recurrenceType = task.recurrenceType
        self.recurrenceDays = task.recurrenceDays
        self.createdAt = task.createdAt
        self.updatedAt = task.updatedAt
        self.isDeleted = task.isDeleted
        self.deletedAt = task.deletedAt
    }
}

public struct PushSessionPayload: Codable, Equatable {
    public var id: String
    public var title: String
    public var date: String
    public var startTime: String
    public var endTime: String
    public var durationMinutes: Int
    public var taskId: String?
    public var tagId: String
    public var createdAt: String
    public var updatedAt: String
    public var isDeleted: Bool
    public var deletedAt: String?

    public init(session: Session) {
        self.id = session.id
        self.title = session.title
        self.date = session.date
        self.startTime = session.startTime
        self.endTime = session.endTime
        self.durationMinutes = session.durationMinutes
        self.taskId = session.taskId
        self.tagId = session.tagId
        self.createdAt = session.createdAt
        self.updatedAt = session.updatedAt
        self.isDeleted = session.isDeleted
        self.deletedAt = session.deletedAt
    }
}

public struct DeleteTombstonePayload: Codable, Equatable {
    public var id: String
    public var deletedAt: String
    public var updatedAt: String
    public var isDeleted: Bool

    public init(id: String, now: Date = Date()) {
        let iso = PomodoroDate.toLocalISOString(now)
        self.id = id
        self.deletedAt = iso
        self.updatedAt = iso
        self.isDeleted = true
    }
}

// MARK: - Live Timer Sync Models

public struct SharedTimerState: Codable, Equatable {
    public var activeMode: TimerMode
    public var status: TimerStatus
    public var sessionStartedAt: String?
    public var startedAt: String?
    public var expectedEndAt: String?
    public var pausedRemainingSeconds: Int?
    public var extraSeconds: Int
    public var selectedTaskId: String?
    public var selectedTagId: String
    public var completedFocusCountInCycle: Int
    public var focusMinutes: Int
    public var shortBreakMinutes: Int
    public var longBreakMinutes: Int

    public init(from record: TimerStateRecord) {
        self.activeMode = record.activeMode
        self.status = record.status
        self.sessionStartedAt = record.sessionStartedAt
        self.startedAt = record.startedAt
        self.expectedEndAt = record.expectedEndAt
        self.pausedRemainingSeconds = record.pausedRemainingSeconds
        self.extraSeconds = record.extraSeconds
        self.selectedTaskId = record.selectedTaskId
        self.selectedTagId = record.selectedTagId
        self.completedFocusCountInCycle = record.completedFocusCountInCycle
        self.focusMinutes = record.focusMinutes
        self.shortBreakMinutes = record.shortBreakMinutes
        self.longBreakMinutes = record.longBreakMinutes
    }
}

public struct SharedStopwatchState: Codable, Equatable {
    public var status: StopwatchStatus
    public var phase: StopwatchPhase
    public var sessionStartedAt: String?
    public var phaseStartedAt: String?
    public var activeElapsedSeconds: Int
    public var breakElapsedSeconds: Int
    public var selectedTaskId: String?
    public var selectedTagId: String

    public init(from record: StopwatchStateRecord) {
        self.status = record.status
        self.phase = record.phase
        self.sessionStartedAt = record.sessionStartedAt
        self.phaseStartedAt = record.phaseStartedAt
        self.activeElapsedSeconds = record.activeElapsedSeconds
        self.breakElapsedSeconds = record.breakElapsedSeconds
        self.selectedTaskId = record.selectedTaskId
        self.selectedTagId = record.selectedTagId
    }
}

public struct SharedLiveState: Codable, Equatable {
    public var activeMode: TimerMode
    public var status: TimerStatus
    public var sessionStartedAt: String?
    public var startedAt: String?
    public var expectedEndAt: String?
    public var pausedRemainingSeconds: Int?
    public var extraSeconds: Int
    public var selectedTaskId: String?
    public var selectedTagId: String
    public var completedFocusCountInCycle: Int
    public var focusMinutes: Int
    public var shortBreakMinutes: Int
    public var longBreakMinutes: Int
    public var timerWriterDeviceId: String?
    public var stopwatch: SharedStopwatchState?

    public init(timer: SharedTimerState, stopwatch: SharedStopwatchState?, timerWriterDeviceId: String?) {
        self.activeMode = timer.activeMode
        self.status = timer.status
        self.sessionStartedAt = timer.sessionStartedAt
        self.startedAt = timer.startedAt
        self.expectedEndAt = timer.expectedEndAt
        self.pausedRemainingSeconds = timer.pausedRemainingSeconds
        self.extraSeconds = timer.extraSeconds
        self.selectedTaskId = timer.selectedTaskId
        self.selectedTagId = timer.selectedTagId
        self.completedFocusCountInCycle = timer.completedFocusCountInCycle
        self.focusMinutes = timer.focusMinutes
        self.shortBreakMinutes = timer.shortBreakMinutes
        self.longBreakMinutes = timer.longBreakMinutes
        self.timerWriterDeviceId = timerWriterDeviceId
        self.stopwatch = stopwatch
    }

    public var timerState: SharedTimerState {
        SharedTimerState(from: TimerStateRecord(
            activeMode: activeMode,
            status: status,
            sessionStartedAt: sessionStartedAt,
            startedAt: startedAt,
            expectedEndAt: expectedEndAt,
            pausedRemainingSeconds: pausedRemainingSeconds,
            extraSeconds: extraSeconds,
            selectedTaskId: selectedTaskId,
            selectedTagId: selectedTagId,
            completedFocusCountInCycle: completedFocusCountInCycle,
            focusMinutes: focusMinutes,
            shortBreakMinutes: shortBreakMinutes,
            longBreakMinutes: longBreakMinutes
        ))
    }
}

public struct LiveTimerSnapshot: Codable, Equatable {
    public var revision: Int
    public var deviceId: String?
    public var updatedAt: String?
    public var state: SharedLiveState?

    public init(revision: Int, deviceId: String?, updatedAt: String?, state: SharedLiveState?) {
        self.revision = revision
        self.deviceId = deviceId
        self.updatedAt = updatedAt
        self.state = state
    }

    public var resolvedTimerWriterDeviceId: String? {
        if let state = state {
            return state.timerWriterDeviceId
        }
        return deviceId
    }
}

public struct LiveTimerPutRequest: Codable, Equatable {
    public var baseRevision: Int
    public var deviceId: String
    public var state: SharedLiveState

    public init(baseRevision: Int, deviceId: String, state: SharedLiveState) {
        self.baseRevision = baseRevision
        self.deviceId = deviceId
        self.state = state
    }
}

public struct LiveTimerSyncMeta: Codable, Equatable {
    public var revision: Int
    public var writerDeviceId: String?

    public init(revision: Int = 0, writerDeviceId: String? = nil) {
        self.revision = revision
        self.writerDeviceId = writerDeviceId
    }
}
