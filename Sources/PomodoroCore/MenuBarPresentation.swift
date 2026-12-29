import Foundation

public enum MenuBarIconKind: Equatable {
    case idle
    case focusRing(progress: Double)
    case breakRing(progress: Double)
    case pausedRing(progress: Double)
    case stopwatchActive
    case stopwatchBreak
}

public struct MenuBarPresentation: Equatable {
    /// Text placed directly beside the icon in the macOS menu bar (tabular digits).
    public let statusTitle: String
    /// Icon style rendered in the macOS menu bar.
    public let iconKind: MenuBarIconKind
    /// Full descriptive tooltip & VoiceOver label.
    public let toolTip: String
    /// Dock tile badge label (`""` clears the badge).
    public let dockBadge: String
    /// Whether a focus/break/stopwatch activity is actively running or paused.
    public let isActive: Bool
}

/// Pure testable presentation logic for the macOS Menu Bar (`NSStatusItem`) & Dock integration.
public enum MenuBarPresenter {
    public static func build(
        timer: TimerStateRecord,
        stopwatch: StopwatchStateRecord,
        todayFocusMinutes: Int,
        dailyGoalHours: Double?,
        displayMode: MenuBarDisplayMode,
        dockBadgeMode: DockBadgeMode,
        timerTaskTitle: String?,
        timerTagName: String?,
        stopwatchTaskTitle: String?,
        stopwatchTagName: String?,
        now: Date = Date()
    ) -> MenuBarPresentation {
        let timerActive = timer.status != .idle
        let stopwatchActive = stopwatch.status == .running

        // 1. Determine icon & live time string
        let iconKind: MenuBarIconKind
        let liveClock: String?
        let activeContext: String?
        let activityLabel: String

        if timerActive {
            let remaining = TimerEngine.remainingSeconds(for: timer, now: now)
            let progress = TimerEngine.progress(for: timer, now: now)
            let clock = PomodoroDate.formatDurationClock(remaining)
            liveClock = timer.status == .paused ? "\(clock) ⏸" : clock
            activeContext = shortened(timerTaskTitle ?? timerTagName, maxLength: 16)
            switch (timer.status, timer.activeMode) {
            case (.paused, _):
                iconKind = .pausedRing(progress: progress)
                activityLabel = "\(timer.activeMode.label) pausiert · \(clock)"
            case (.running, .focus):
                iconKind = .focusRing(progress: progress)
                activityLabel = "Fokus · \(clock) übrig"
            case (.running, .shortBreak), (.running, .longBreak):
                iconKind = .breakRing(progress: progress)
                activityLabel = "\(timer.activeMode.label) · \(clock) übrig"
            case (.idle, _):
                iconKind = .idle
                activityLabel = "Bereit"
            }
        } else if stopwatchActive {
            let elapsed = stopwatch.phase == .active
                ? StopwatchEngine.totalActiveSeconds(stopwatch, now: now)
                : StopwatchEngine.totalBreakSeconds(stopwatch, now: now)
            let clock = PomodoroDate.formatElapsedClock(elapsed)
            liveClock = stopwatch.phase == .break ? "Pause \(clock)" : clock
            activeContext = shortened(stopwatchTaskTitle ?? stopwatchTagName, maxLength: 16)
            iconKind = stopwatch.phase == .active ? .stopwatchActive : .stopwatchBreak
            activityLabel = stopwatch.phase == .active
                ? "Stoppuhr aktiv · \(clock)"
                : "Stoppuhr Pause · \(clock)"
        } else {
            iconKind = .idle
            liveClock = nil
            activeContext = nil
            activityLabel = "Bereit"
        }

        // 2. Menu bar title according to displayMode
        let statusTitle: String
        switch displayMode {
        case .iconOnly:
            statusTitle = ""
        case .compact:
            statusTitle = liveClock.map { " \($0)" } ?? ""
        case .withContext:
            if let clock = liveClock {
                if let ctx = activeContext, !ctx.isEmpty {
                    statusTitle = " \(clock) · \(ctx)"
                } else {
                    statusTitle = " \(clock)"
                }
            } else {
                statusTitle = ""
            }
        case .withDailyGoal:
            if let clock = liveClock {
                statusTitle = " \(clock)"
            } else if todayFocusMinutes > 0 || dailyGoalHours != nil {
                let done = PomodoroDate.formatHoursClock(todayFocusMinutes)
                if let goal = dailyGoalHours, goal > 0 {
                    let goalStr = PomodoroDate.formatHoursClock(Int((goal * 60).rounded()))
                    statusTitle = " \(done)/\(goalStr)"
                } else {
                    statusTitle = " \(done)"
                }
            } else {
                statusTitle = ""
            }
        }

        // 3. Dock tile badge
        let dockBadge: String
        switch dockBadgeMode {
        case .off:
            dockBadge = ""
        case .remainingTime:
            if timerActive {
                let rem = TimerEngine.remainingSeconds(for: timer, now: now)
                let clock = PomodoroDate.formatDurationClock(rem)
                dockBadge = timer.status == .paused ? "⏸" : clock
            } else if stopwatchActive {
                let sec = StopwatchEngine.totalActiveSeconds(stopwatch, now: now)
                dockBadge = stopwatch.phase == .break ? "⏸" : PomodoroDate.formatElapsedClock(sec)
            } else {
                dockBadge = ""
            }
        case .todayFocus:
            dockBadge = todayFocusMinutes > 0 ? PomodoroDate.formatHoursClock(todayFocusMinutes) : ""
        }

        // 4. Tooltip / VoiceOver
        var parts = ["Pomodoro", activityLabel]
        if let ctx = timerActive ? (timerTaskTitle ?? timerTagName) : (stopwatchActive ? (stopwatchTaskTitle ?? stopwatchTagName) : nil), !ctx.isEmpty {
            parts.append(ctx)
        }
        let todayStr = "Heute \(PomodoroDate.formatMinutesLong(todayFocusMinutes))"
        if let goal = dailyGoalHours, goal > 0 {
            let goalMin = Int((goal * 60).rounded())
            parts.append("\(todayStr) / \(PomodoroDate.formatMinutesLong(goalMin))")
        } else {
            parts.append(todayStr)
        }

        return MenuBarPresentation(
            statusTitle: statusTitle,
            iconKind: iconKind,
            toolTip: parts.joined(separator: " · "),
            dockBadge: dockBadge,
            isActive: timerActive || stopwatchActive
        )
    }

    public static func shortened(_ text: String?, maxLength: Int) -> String? {
        guard let raw = text?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        guard raw.count > maxLength, maxLength >= 3 else { return raw }
        let prefix = raw.prefix(maxLength - 1).trimmingCharacters(in: .whitespaces)
        return "\(prefix)…"
    }
}
