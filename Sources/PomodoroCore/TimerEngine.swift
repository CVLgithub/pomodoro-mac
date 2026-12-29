import Foundation

/// Pure Pomodoro timer state machine matching `src/services/timer/timerEngine.ts`.
public enum TimerEngine {
    public static func createDefaultState(now: Date = Date()) -> TimerStateRecord {
        TimerStateRecord(updatedAt: PomodoroDate.toLocalISOString(now))
    }

    public static func durationSeconds(for state: TimerStateRecord, mode: TimerMode? = nil) -> Int {
        switch mode ?? state.activeMode {
        case .focus: return max(1, state.focusMinutes) * 60
        case .shortBreak: return max(1, state.shortBreakMinutes) * 60
        case .longBreak: return max(1, state.longBreakMinutes) * 60
        }
    }

    public static func sessionSeconds(for state: TimerStateRecord) -> Int {
        durationSeconds(for: state) + max(0, state.extraSeconds)
    }

    public static func remainingSeconds(for state: TimerStateRecord, now: Date = Date()) -> Int {
        if state.status == .running, let endISO = state.expectedEndAt, let endDate = PomodoroDate.parseISO(endISO) {
            return max(0, PomodoroDate.differenceInSeconds(future: endDate, from: now))
        }
        if state.status == .paused, let paused = state.pausedRemainingSeconds {
            return max(0, paused)
        }
        return durationSeconds(for: state)
    }

    public static func elapsedSeconds(for state: TimerStateRecord, now: Date = Date()) -> Int {
        max(0, sessionSeconds(for: state) - remainingSeconds(for: state, now: now))
    }

    /// 0.0 (start/idle) to 1.0 (done).
    public static func progress(for state: TimerStateRecord, now: Date = Date()) -> Double {
        let total = sessionSeconds(for: state)
        guard total > 0, state.status != .idle else { return 0 }
        let elapsed = elapsedSeconds(for: state, now: now)
        return min(1.0, max(0.0, Double(elapsed) / Double(total)))
    }

    public static func isExpired(_ state: TimerStateRecord, now: Date = Date()) -> Bool {
        state.status == .running && state.expectedEndAt != nil && remainingSeconds(for: state, now: now) <= 0
    }

    public static func trackedFocusMinutes(for state: TimerStateRecord, now: Date = Date()) -> Int {
        let elapsed = elapsedSeconds(for: state, now: now)
        guard elapsed >= PomodoroConstants.minRecordedSeconds else { return 0 }
        return max(1, Int((Double(elapsed) / 60.0).rounded()))
    }

    public static func withMode(_ state: TimerStateRecord, mode: TimerMode, now: Date = Date()) -> TimerStateRecord {
        var next = state
        next.activeMode = mode
        next.status = .idle
        next.sessionStartedAt = nil
        next.startedAt = nil
        next.expectedEndAt = nil
        next.pausedRemainingSeconds = nil
        next.extraSeconds = 0
        next.updatedAt = PomodoroDate.toLocalISOString(now)
        return next
    }

    public static func withDurations(
        _ state: TimerStateRecord,
        focusMinutes: Int? = nil,
        shortBreakMinutes: Int? = nil,
        longBreakMinutes: Int? = nil,
        now: Date = Date()
    ) -> TimerStateRecord {
        var next = state
        if let f = focusMinutes { next.focusMinutes = min(PomodoroConstants.maxTimerMinutes, max(1, f)) }
        if let s = shortBreakMinutes { next.shortBreakMinutes = min(PomodoroConstants.maxTimerMinutes, max(1, s)) }
        if let l = longBreakMinutes { next.longBreakMinutes = min(PomodoroConstants.maxTimerMinutes, max(1, l)) }
        next.updatedAt = PomodoroDate.toLocalISOString(now)
        return next
    }

    public static func start(_ state: TimerStateRecord, now: Date = Date()) -> TimerStateRecord {
        let startISO = PomodoroDate.toLocalISOString(now)
        let dur = durationSeconds(for: state)
        let endISO = PomodoroDate.toLocalISOString(PomodoroDate.addSeconds(to: now, seconds: dur))
        var next = state
        next.status = .running
        next.sessionStartedAt = state.sessionStartedAt ?? startISO
        next.startedAt = startISO
        next.expectedEndAt = endISO
        next.pausedRemainingSeconds = nil
        next.extraSeconds = 0
        next.updatedAt = startISO
        return next
    }

    public static func pause(_ state: TimerStateRecord, now: Date = Date()) -> TimerStateRecord {
        var next = state
        next.status = .paused
        next.startedAt = nil
        next.expectedEndAt = nil
        next.pausedRemainingSeconds = remainingSeconds(for: state, now: now)
        next.updatedAt = PomodoroDate.toLocalISOString(now)
        return next
    }

    public static func resume(_ state: TimerStateRecord, now: Date = Date()) -> TimerStateRecord {
        let remaining = state.pausedRemainingSeconds ?? durationSeconds(for: state)
        let startISO = PomodoroDate.toLocalISOString(now)
        var next = state
        next.status = .running
        next.startedAt = startISO
        next.expectedEndAt = PomodoroDate.toLocalISOString(PomodoroDate.addSeconds(to: now, seconds: remaining))
        next.pausedRemainingSeconds = nil
        next.updatedAt = startISO
        return next
    }

    public static func extend(_ state: TimerStateRecord, seconds: Int, now: Date = Date()) -> TimerStateRecord {
        guard seconds > 0 else { return state }
        var next = state
        if state.status == .running, let endISO = state.expectedEndAt, let endDate = PomodoroDate.parseISO(endISO) {
            next.expectedEndAt = PomodoroDate.toLocalISOString(PomodoroDate.addSeconds(to: endDate, seconds: seconds))
            next.extraSeconds = state.extraSeconds + seconds
            next.updatedAt = PomodoroDate.toLocalISOString(now)
            return next
        }
        if state.status == .paused, let paused = state.pausedRemainingSeconds {
            next.pausedRemainingSeconds = paused + seconds
            next.extraSeconds = state.extraSeconds + seconds
            next.updatedAt = PomodoroDate.toLocalISOString(now)
            return next
        }
        return state
    }

    public static func reset(_ state: TimerStateRecord, now: Date = Date()) -> TimerStateRecord {
        var next = state
        next.status = .idle
        next.sessionStartedAt = nil
        next.startedAt = nil
        next.expectedEndAt = nil
        next.pausedRemainingSeconds = nil
        next.extraSeconds = 0
        next.updatedAt = PomodoroDate.toLocalISOString(now)
        return next
    }

    public static func finishNow(_ state: TimerStateRecord, now: Date = Date()) -> TimerStateRecord {
        let finished = reset(state, now: now)
        return state.activeMode == .focus ? finished : withMode(finished, mode: .focus, now: now)
    }

    public static func complete(
        _ state: TimerStateRecord,
        autoSwitchToBreaks: Bool = true,
        completedAt: Date = Date()
    ) -> TimerCompletionResult {
        let completedISO = state.expectedEndAt ?? PomodoroDate.toLocalISOString(completedAt)
        let isFocus = state.activeMode == .focus
        let completedCount = isFocus
            ? (state.completedFocusCountInCycle + 1) % PomodoroConstants.focusCycleLength
            : state.completedFocusCountInCycle
        let nextMode: TimerMode
        if isFocus {
            if autoSwitchToBreaks {
                nextMode = completedCount == 0 ? .longBreak : .shortBreak
            } else {
                nextMode = .focus
            }
        } else {
            nextMode = .focus
        }

        var next = state
        next.activeMode = nextMode
        next.status = .idle
        next.sessionStartedAt = nil
        next.startedAt = nil
        next.expectedEndAt = nil
        next.pausedRemainingSeconds = nil
        next.extraSeconds = 0
        next.completedFocusCountInCycle = completedCount
        next.updatedAt = completedISO

        return TimerCompletionResult(completedMode: state.activeMode, completedAt: completedISO, nextState: next)
    }

    public static func buildFocusSession(
        from state: TimerStateRecord,
        task: PomodoroTask?,
        endedAt: Date = Date(),
        id: String = UUID().uuidString.lowercased()
    ) -> Session? {
        let endedISO = PomodoroDate.toLocalISOString(endedAt)
        let minutes = trackedFocusMinutes(for: state, now: endedAt)
        guard minutes > 0 else { return nil }
        let startISO = state.sessionStartedAt ?? state.startedAt ?? endedISO
        return Session(
            id: id,
            title: task?.title ?? PomodoroConstants.freeSessionTitle,
            date: PomodoroDate.formatDateKey(fromISO: startISO),
            startTime: startISO,
            endTime: endedISO,
            durationMinutes: minutes,
            taskId: task?.id,
            tagId: task?.tagId ?? state.selectedTagId,
            syncStatus: .pending,
            createdAt: endedISO,
            updatedAt: endedISO
        )
    }

    /// Current cycle round (1...4), matching `src/utils/timerCycle.ts`.
    public static func cycleRound(
        mode: TimerMode,
        completedFocusCountInCycle: Int,
        cycleLength: Int = PomodoroConstants.focusCycleLength
    ) -> Int {
        let completed = max(0, min(completedFocusCountInCycle, cycleLength))
        if mode == .focus {
            return min(completed + 1, cycleLength)
        }
        if mode == .longBreak && completed == 0 {
            return cycleLength
        }
        return max(1, completed)
    }

    /// Smart step: 1-minute steps below 10 min, 5-minute steps at 10+ min.
    public static func stepDurationMinutes(
        current: Int,
        direction: Int,
        max maxMinutes: Int = PomodoroConstants.maxTimerMinutes,
        min minMinutes: Int = 1
    ) -> Int {
        let coarseFrom = 10
        let coarseStep = 5
        let next: Int
        if direction >= 0 {
            next = current < coarseFrom
                ? current + 1
                : ((current / coarseStep) + 1) * coarseStep
        } else {
            next = current <= coarseFrom
                ? current - 1
                : (((current + coarseStep - 1) / coarseStep) - 1) * coarseStep
        }
        return Swift.min(maxMinutes, Swift.max(minMinutes, next))
    }
}

/// Pure Stopwatch state machine matching `src/store/stopwatchStore.ts`.
public enum StopwatchEngine {
    public static func elapsedInCurrentPhase(_ state: StopwatchStateRecord, now: Date = Date()) -> Int {
        guard state.status == .running,
              let phaseISO = state.phaseStartedAt,
              let phaseDate = PomodoroDate.parseISO(phaseISO) else {
            return 0
        }
        return max(0, Int(floor(now.timeIntervalSince(phaseDate))))
    }

    public static func totalActiveSeconds(_ state: StopwatchStateRecord, now: Date = Date()) -> Int {
        state.activeElapsedSeconds + (state.status == .running && state.phase == .active ? elapsedInCurrentPhase(state, now: now) : 0)
    }

    public static func totalBreakSeconds(_ state: StopwatchStateRecord, now: Date = Date()) -> Int {
        state.breakElapsedSeconds + (state.status == .running && state.phase == .break ? elapsedInCurrentPhase(state, now: now) : 0)
    }

    public static func start(_ state: StopwatchStateRecord, now: Date = Date()) -> StopwatchStateRecord {
        guard state.status == .idle else { return state }
        let iso = PomodoroDate.toLocalISOString(now)
        var next = state
        next.status = .running
        next.phase = .active
        next.sessionStartedAt = iso
        next.phaseStartedAt = iso
        next.activeElapsedSeconds = 0
        next.breakElapsedSeconds = 0
        return next
    }

    public static func switchPhase(_ state: StopwatchStateRecord, now: Date = Date()) -> StopwatchStateRecord {
        guard state.status == .running else { return state }
        let elapsed = elapsedInCurrentPhase(state, now: now)
        var next = state
        if state.phase == .active {
            next.activeElapsedSeconds += elapsed
            next.phase = .break
        } else {
            next.breakElapsedSeconds += elapsed
            next.phase = .active
        }
        next.phaseStartedAt = PomodoroDate.toLocalISOString(now)
        return next
    }

    public static func stop(
        _ state: StopwatchStateRecord,
        task: PomodoroTask?,
        now: Date = Date(),
        sessionId: String = UUID().uuidString.lowercased()
    ) -> (nextState: StopwatchStateRecord, session: Session?) {
        guard state.status == .running else { return (state, nil) }
        let activeSeconds = totalActiveSeconds(state, now: now)
        let nowISO = PomodoroDate.toLocalISOString(now)
        let startISO = state.sessionStartedAt ?? nowISO

        var reset = state
        reset.status = .idle
        reset.phase = .active
        reset.sessionStartedAt = nil
        reset.phaseStartedAt = nil
        reset.activeElapsedSeconds = 0
        reset.breakElapsedSeconds = 0

        guard activeSeconds >= PomodoroConstants.minRecordedSeconds else {
            return (reset, nil)
        }

        let session = Session(
            id: sessionId,
            title: task?.title ?? PomodoroConstants.freeSessionTitle,
            date: PomodoroDate.formatDateKey(fromISO: startISO),
            startTime: startISO,
            endTime: nowISO,
            durationMinutes: max(1, Int((Double(activeSeconds) / 60.0).rounded())),
            taskId: task?.id,
            tagId: task?.tagId ?? state.selectedTagId,
            syncStatus: .pending,
            createdAt: nowISO,
            updatedAt: nowISO
        )
        return (reset, session)
    }
}
