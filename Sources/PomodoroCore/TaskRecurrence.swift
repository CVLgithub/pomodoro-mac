import Foundation

public enum TaskSectionKind: String, CaseIterable {
    case overdue
    case today
    case upcoming
    case recurring
    case noDate
    case completed

    public var title: String {
        switch self {
        case .overdue: return "Überfällig"
        case .today: return "Heute"
        case .upcoming: return "Demnächst"
        case .recurring: return "Wiederkehrend"
        case .noDate: return "Ohne Datum"
        case .completed: return "Erledigt"
        }
    }
}

public struct TaskSection: Equatable {
    public let kind: TaskSectionKind
    public let tasks: [PomodoroTask]

    public init(kind: TaskSectionKind, tasks: [PomodoroTask]) {
        self.kind = kind
        self.tasks = tasks
    }
}

/// Weekly task recurrence & task list grouping matching `src/utils/taskRecurrence.ts`.
public enum TaskRecurrence {
    public static let weekdayOrder: [Int] = [1, 2, 3, 4, 5, 6, 0]

    private static let labels: [Int: String] = [
        0: "So", 1: "Mo", 2: "Di", 3: "Mi", 4: "Do", 5: "Fr", 6: "Sa"
    ]

    public static func sortWeekdays(_ days: [Int]) -> [Int] {
        let valid = Set(days.filter { (0...6).contains($0) })
        return weekdayOrder.filter { valid.contains($0) }
    }

    public static func normalize(
        type: String?,
        days: [Int]?
    ) -> (recurrenceType: TaskRecurrenceType, recurrenceDays: [Int]) {
        guard type == TaskRecurrenceType.weekly.rawValue else {
            return (.none, [])
        }
        let sorted = sortWeekdays(days ?? [])
        return sorted.isEmpty ? (.none, []) : (.weekly, sorted)
    }

    public static func weekdayLabel(_ day: Int) -> String {
        labels[day] ?? ""
    }

    public static func formatDays(_ days: [Int]) -> String {
        sortWeekdays(days).map(weekdayLabel).joined(separator: ", ")
    }

    public static func isRecurring(_ task: PomodoroTask) -> Bool {
        task.recurrenceType == .weekly && !task.recurrenceDays.isEmpty
    }

    public static func occurrenceKey(taskId: String, dateKey: String) -> String {
        "\(taskId):\(dateKey)"
    }

    public static func completionLookup(_ completions: [TaskOccurrenceCompletion]) -> [String: TaskOccurrenceCompletion] {
        var map: [String: TaskOccurrenceCompletion] = [:]
        for c in completions {
            map[occurrenceKey(taskId: c.taskId, dateKey: c.date)] = c
        }
        return map
    }

    public static func doesOccur(_ task: PomodoroTask, on dateKey: String) -> Bool {
        if isRecurring(task) {
            guard let startDate = task.date, startDate <= dateKey else { return false }
            guard let weekday = PomodoroDate.jsWeekday(forDateKey: dateKey) else { return false }
            return task.recurrenceDays.contains(weekday)
        }
        return task.date == dateKey
    }

    public static func isCompleted(_ task: PomodoroTask, on dateKey: String, lookup: [String: TaskOccurrenceCompletion]) -> Bool {
        if isRecurring(task) {
            return lookup[occurrenceKey(taskId: task.id, dateKey: dateKey)] != nil
        }
        return task.isCompleted
    }

    public static func resolvedOccurrences(
        tasks: [PomodoroTask],
        for dateKey: String,
        lookup: [String: TaskOccurrenceCompletion]
    ) -> [ResolvedTaskOccurrence] {
        tasks
            .filter { !$0.isDeleted && doesOccur($0, on: dateKey) }
            .map { task in
                let completion = lookup[occurrenceKey(taskId: task.id, dateKey: dateKey)]
                let done = isRecurring(task) ? (completion != nil) : task.isCompleted
                return ResolvedTaskOccurrence(
                    key: occurrenceKey(taskId: task.id, dateKey: dateKey),
                    task: task,
                    occurrenceDate: dateKey,
                    isCompleted: done,
                    completedAt: isRecurring(task) ? completion?.completedAt : task.completedAt
                )
            }
            .sorted { left, right in
                if left.isCompleted != right.isCompleted { return !left.isCompleted }
                let ld = left.task.date ?? "9999-99-99"
                let rd = right.task.date ?? "9999-99-99"
                if ld != rd { return ld < rd }
                return left.task.title.localizedCaseInsensitiveCompare(right.task.title) == .orderedAscending
            }
    }

    public static func resolvedOccurrences(
        tasks: [PomodoroTask],
        from startKey: String,
        to endKey: String,
        lookup: [String: TaskOccurrenceCompletion]
    ) -> [ResolvedTaskOccurrence] {
        var result: [ResolvedTaskOccurrence] = []
        for task in tasks where !task.isDeleted {
            if isRecurring(task) {
                let firstKey = (task.date != nil && task.date! > startKey) ? task.date! : startKey
                var current = firstKey
                while current <= endKey {
                    if doesOccur(task, on: current) {
                        let c = lookup[occurrenceKey(taskId: task.id, dateKey: current)]
                        result.append(ResolvedTaskOccurrence(
                            key: occurrenceKey(taskId: task.id, dateKey: current),
                            task: task,
                            occurrenceDate: current,
                            isCompleted: c != nil,
                            completedAt: c?.completedAt
                        ))
                    }
                    let next = PomodoroDate.addDays(toDateKey: current, days: 1)
                    if next <= current { break }
                    current = next
                }
            } else if let date = task.date, date >= startKey && date <= endKey {
                result.append(ResolvedTaskOccurrence(
                    key: occurrenceKey(taskId: task.id, dateKey: date),
                    task: task,
                    occurrenceDate: date,
                    isCompleted: task.isCompleted,
                    completedAt: task.completedAt
                ))
            }
        }
        return result.sorted { left, right in
            if left.isCompleted != right.isCompleted { return !left.isCompleted }
            if left.occurrenceDate != right.occurrenceDate { return left.occurrenceDate < right.occurrenceDate }
            return left.task.title.localizedCaseInsensitiveCompare(right.task.title) == .orderedAscending
        }
    }

    /// Groups tasks into standard Pomodoro sections (`Überfällig`, `Heute`, `Demnächst`, `Wiederkehrend`, `Ohne Datum`, `Erledigt`).
    public static func groupTasks(
        _ tasks: [PomodoroTask],
        todayKey: String,
        tagFilterId: String? = nil
    ) -> [TaskSection] {
        let filtered = tasks.filter { task in
            !task.isDeleted && (tagFilterId == nil || task.tagId == tagFilterId)
        }
        var overdue: [PomodoroTask] = []
        var today: [PomodoroTask] = []
        var upcoming: [PomodoroTask] = []
        var recurring: [PomodoroTask] = []
        var noDate: [PomodoroTask] = []
        var completed: [PomodoroTask] = []

        for task in filtered {
            if isRecurring(task) {
                recurring.append(task)
            } else if task.isCompleted {
                completed.append(task)
            } else if let date = task.date {
                if date < todayKey {
                    overdue.append(task)
                } else if date == todayKey {
                    today.append(task)
                } else {
                    upcoming.append(task)
                }
            } else {
                noDate.append(task)
            }
        }

        let sortByDateAndTitle: (PomodoroTask, PomodoroTask) -> Bool = { a, b in
            let ad = a.date ?? "9999-99-99"
            let bd = b.date ?? "9999-99-99"
            if ad != bd { return ad < bd }
            return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
        }

        let buckets: [(TaskSectionKind, [PomodoroTask])] = [
            (.overdue, overdue.sorted(by: sortByDateAndTitle)),
            (.today, today.sorted(by: sortByDateAndTitle)),
            (.upcoming, upcoming.sorted(by: sortByDateAndTitle)),
            (.recurring, recurring.sorted(by: sortByDateAndTitle)),
            (.noDate, noDate.sorted(by: sortByDateAndTitle)),
            (.completed, completed.sorted { ($0.completedAt ?? $0.updatedAt) > ($1.completedAt ?? $1.updatedAt) })
        ]
        return buckets.compactMap { kind, items in items.isEmpty ? nil : TaskSection(kind: kind, tasks: items) }
    }
}
