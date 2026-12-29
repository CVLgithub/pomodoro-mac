import Foundation

public enum StatsPeriod: String, CaseIterable, Equatable {
    case day
    case week
    case month
    case all

    public var label: String {
        switch self {
        case .day: return "Tag"
        case .week: return "Woche"
        case .month: return "Monat"
        case .all: return "Gesamt"
        }
    }
}

public struct StatsRange: Equatable {
    public let startKey: String
    public let endKey: String

    public init(startKey: String, endKey: String) {
        self.startKey = startKey
        self.endKey = endKey
    }
}

public struct StatsBar: Equatable {
    public let key: String
    public let label: String
    public let minutes: Int
    public let isCurrent: Bool

    public init(key: String, label: String, minutes: Int, isCurrent: Bool) {
        self.key = key
        self.label = label
        self.minutes = minutes
        self.isCurrent = isCurrent
    }
}

public struct TagMinutes: Equatable {
    public let tagId: String
    public let minutes: Int

    public init(tagId: String, minutes: Int) {
        self.tagId = tagId
        self.minutes = minutes
    }
}

public struct StatsSummary: Equatable {
    public let totalMinutes: Int
    public let activeDays: Int
    public let averageMinutesPerActiveDay: Int
    public let tags: [TagMinutes]
}

public struct TagTaskStats: Equatable {
    public let key: String
    public let taskId: String?
    public let title: String
    public let minutes: Int
    public let sessionCount: Int
}

public struct PeriodComparison: Equatable {
    public let previousMinutes: Int
    public let changePercent: Int?
    public let label: String
}

/// Statistics computation matching `src/utils/stats.ts`.
public enum StatsCalculator {
    private static let weekdayLabels = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
    private static let monthLabels = ["Jan", "Feb", "Mär", "Apr", "Mai", "Jun", "Jul", "Aug", "Sep", "Okt", "Nov", "Dez"]
    private static let monthNames = [
        "Januar", "Februar", "März", "April", "Mai", "Juni",
        "Juli", "August", "September", "Oktober", "November", "Dezember"
    ]
    private static let allTimeMonths = 12

    public static func range(for period: StatsPeriod, anchor: Date) -> StatsRange? {
        switch period {
        case .all:
            return nil
        case .day:
            let key = PomodoroDate.formatDateKey(anchor)
            return StatsRange(startKey: key, endKey: key)
        case .week:
            let start = PomodoroDate.weekStart(for: anchor)
            let end = PomodoroDate.addDays(to: start, days: 6)
            return StatsRange(startKey: PomodoroDate.formatDateKey(start), endKey: PomodoroDate.formatDateKey(end))
        case .month:
            let start = PomodoroDate.monthStart(for: anchor)
            let end = PomodoroDate.monthEnd(for: anchor)
            return StatsRange(startKey: PomodoroDate.formatDateKey(start), endKey: PomodoroDate.formatDateKey(end))
        }
    }

    public static func shiftAnchor(period: StatsPeriod, anchor: Date, direction: Int) -> Date {
        let dir = direction >= 0 ? 1 : -1
        switch period {
        case .day:
            return PomodoroDate.addDays(to: anchor, days: dir)
        case .week:
            return PomodoroDate.addDays(to: anchor, days: 7 * dir)
        case .month:
            let cal = PomodoroDate.calendar
            let start = PomodoroDate.monthStart(for: anchor)
            return cal.date(byAdding: .month, value: dir, to: start) ?? anchor
        case .all:
            return anchor
        }
    }

    public static func filterSessions(_ sessions: [Session], in range: StatsRange?) -> [Session] {
        let active = sessions.filter { !$0.isDeleted }
        guard let range = range else { return active }
        return active.filter { $0.date >= range.startKey && $0.date <= range.endKey }
    }

    public static func formatRangeLabel(period: StatsPeriod, anchor: Date, todayKey: String) -> String {
        guard let range = range(for: period, anchor: anchor),
              let start = PomodoroDate.parseDateKey(range.startKey),
              let end = PomodoroDate.parseDateKey(range.endKey) else {
            return "Gesamter Zeitraum"
        }
        let cal = PomodoroDate.calendar
        let sc = cal.dateComponents([.year, .month, .day], from: start)
        let ec = cal.dateComponents([.year, .month, .day], from: end)
        let sMonth = max(0, min(11, (sc.month ?? 1) - 1))
        let eMonth = max(0, min(11, (ec.month ?? 1) - 1))

        switch period {
        case .all:
            return "Gesamter Zeitraum"
        case .day:
            return range.startKey == todayKey
                ? "Heute"
                : "\(sc.day ?? 1). \(monthNames[sMonth]) \(sc.year ?? 2026)"
        case .month:
            return "\(monthNames[sMonth]) \(sc.year ?? 2026)"
        case .week:
            if sMonth == eMonth {
                return "\(sc.day ?? 1).–\(ec.day ?? 1). \(monthNames[eMonth])"
            }
            return "\(sc.day ?? 1). \(monthLabels[sMonth]) – \(ec.day ?? 1). \(monthLabels[eMonth])"
        }
    }

    public static func buildBars(
        period: StatsPeriod,
        anchor: Date,
        sessions: [Session],
        todayKey: String
    ) -> [StatsBar] {
        let active = sessions.filter { !$0.isDeleted }
        if period == .day { return [] }

        if period == .all {
            var totals: [String: Int] = [:]
            for s in active {
                let key = String(s.date.prefix(7))
                totals[key, default: 0] += s.durationMinutes
            }
            guard let todayDate = PomodoroDate.parseDateKey(todayKey) else { return [] }
            let cal = PomodoroDate.calendar
            let todayStart = PomodoroDate.monthStart(for: todayDate)
            return (0..<allTimeMonths).map { index in
                let offset = -(allTimeMonths - 1 - index)
                let monthDate = cal.date(byAdding: .month, value: offset, to: todayStart) ?? todayStart
                let key = String(PomodoroDate.formatDateKey(monthDate).prefix(7))
                let monthIdx = max(0, min(11, cal.component(.month, from: monthDate) - 1))
                return StatsBar(
                    key: key,
                    label: monthLabels[monthIdx],
                    minutes: totals[key] ?? 0,
                    isCurrent: index == allTimeMonths - 1
                )
            }
        }

        guard let range = range(for: period, anchor: anchor) else { return [] }
        var totals: [String: Int] = [:]
        for s in active {
            totals[s.date, default: 0] += s.durationMinutes
        }
        var bars: [StatsBar] = []
        var key = range.startKey
        var index = 0
        while key <= range.endKey {
            let label: String
            if period == .week {
                label = index < weekdayLabels.count ? weekdayLabels[index] : ""
            } else {
                label = index % 7 == 0 ? "\(index + 1)" : ""
            }
            bars.append(StatsBar(key: key, label: label, minutes: totals[key] ?? 0, isCurrent: key == todayKey))
            let next = PomodoroDate.addDays(toDateKey: key, days: 1)
            if next <= key { break }
            key = next
            index += 1
        }
        return bars
    }

    public static func summarize(_ sessions: [Session]) -> StatsSummary {
        let active = sessions.filter { !$0.isDeleted }
        let total = active.reduce(0) { $0 + $1.durationMinutes }
        let days = Set(active.map { $0.date }).count
        var byTag: [String: Int] = [:]
        for s in active {
            byTag[s.tagId, default: 0] += s.durationMinutes
        }
        let sortedTags = byTag
            .map { TagMinutes(tagId: $0.key, minutes: $0.value) }
            .sorted { $0.minutes > $1.minutes }
        let avg = days == 0 ? 0 : Int((Double(total) / Double(days)).rounded())
        return StatsSummary(totalMinutes: total, activeDays: days, averageMinutesPerActiveDay: avg, tags: sortedTags)
    }

    public static func summarizeTagTasks(
        sessions: [Session],
        tagId: String,
        taskTitlesById: [String: String] = [:]
    ) -> [TagTaskStats] {
        var map: [String: (taskId: String?, title: String, minutes: Int, count: Int)] = [:]
        for s in sessions where !s.isDeleted && s.tagId == tagId {
            let rawTitle = (s.taskId.flatMap { taskTitlesById[$0] } ?? s.title).trimmingCharacters(in: .whitespacesAndNewlines)
            let title = rawTitle.isEmpty ? "Session" : rawTitle
            let key = s.taskId.map { "task:\($0)" } ?? "title:\(title.lowercased())"
            if var existing = map[key] {
                existing.minutes += s.durationMinutes
                existing.count += 1
                map[key] = existing
            } else {
                map[key] = (s.taskId, title, s.durationMinutes, 1)
            }
        }
        return map.map { key, v in
            TagTaskStats(key: key, taskId: v.taskId, title: v.title, minutes: v.minutes, sessionCount: v.count)
        }.sorted { a, b in
            if a.minutes != b.minutes { return a.minutes > b.minutes }
            return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
        }
    }

    public static func computeFocusStreak(sessions: [Session], todayKey: String) -> Int {
        let activeDays = Set(sessions.filter { !$0.isDeleted && $0.durationMinutes > 0 }.map { $0.date })
        var cursor = activeDays.contains(todayKey) ? todayKey : PomodoroDate.addDays(toDateKey: todayKey, days: -1)
        var streak = 0
        while activeDays.contains(cursor) {
            streak += 1
            cursor = PomodoroDate.addDays(toDateKey: cursor, days: -1)
        }
        return streak
    }

    public static func comparePreviousPeriod(
        period: StatsPeriod,
        anchor: Date,
        sessions: [Session],
        currentMinutes: Int,
        todayKey: String? = nil
    ) -> PeriodComparison? {
        guard period != .all,
              let currentRange = range(for: period, anchor: anchor),
              let fullPrev = range(for: period, anchor: shiftAnchor(period: period, anchor: anchor, direction: -1)) else {
            return nil
        }

        let prevRange: StatsRange
        if let todayKey = todayKey, currentRange.startKey <= todayKey && todayKey < currentRange.endKey,
           let startDate = PomodoroDate.parseDateKey(currentRange.startKey),
           let todayDate = PomodoroDate.parseDateKey(todayKey) {
            let days = Int((todayDate.timeIntervalSince(startDate) / 86400.0).rounded())
            let truncEnd = PomodoroDate.addDays(toDateKey: fullPrev.startKey, days: max(0, days))
            prevRange = StatsRange(startKey: fullPrev.startKey, endKey: min(truncEnd, fullPrev.endKey))
        } else {
            prevRange = fullPrev
        }

        let prevMinutes = filterSessions(sessions, in: prevRange).reduce(0) { $0 + $1.durationMinutes }
        let change: Int? = prevMinutes == 0
            ? nil
            : Int(((Double(currentMinutes - prevMinutes) / Double(prevMinutes)) * 100.0).rounded())
        let label: String
        switch period {
        case .day: label = "Vortag"
        case .week: label = "Vorwoche"
        case .month: label = "Vormonat"
        case .all: label = ""
        }
        return PeriodComparison(previousMinutes: prevMinutes, changePercent: change, label: label)
    }

    public static func formatPeriodComparison(_ comparison: PeriodComparison) -> String? {
        guard let pct = comparison.changePercent else { return nil }
        if pct == 0 {
            switch comparison.label {
            case "Vortag": return "wie am Vortag"
            case "Vorwoche": return "wie in der Vorwoche"
            default: return "wie im Vormonat"
            }
        }
        let sign = pct > 0 ? "+" : "−"
        return "\(sign)\(abs(pct)) % ggü. \(comparison.label)"
    }
}
