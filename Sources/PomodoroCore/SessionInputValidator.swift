import Foundation

public struct ManualSessionDraft: Equatable {
    public var title: String
    public var date: String
    public var startTime: String
    public var endTime: String

    public init(title: String, date: String, startTime: String, endTime: String) {
        self.title = title
        self.date = date
        self.startTime = startTime
        self.endTime = endTime
    }
}

public struct SessionEditDraft: Equatable {
    public var title: String
    public var date: String
    public var startTime: String
    public var endTime: String
    public var focusMinutes: String
    public var pauseMinutes: String

    public init(
        title: String,
        date: String,
        startTime: String,
        endTime: String,
        focusMinutes: String,
        pauseMinutes: String
    ) {
        self.title = title
        self.date = date
        self.startTime = startTime
        self.endTime = endTime
        self.focusMinutes = focusMinutes
        self.pauseMinutes = pauseMinutes
    }
}

public struct SessionEditResult: Equatable {
    public let title: String
    public let date: String
    public let startTime: String
    public let endTime: String
    public let durationMinutes: Int
}

public struct ValidationError: Error, LocalizedError, Equatable {
    public let message: String
    public var errorDescription: String? { message }
    public init(_ message: String) { self.message = message }
}

/// Session input & edit validation matching `src/utils/sessionInput.ts`.
public enum SessionInputValidator {
    public static func createLocalDate(dateInput: String, timeInput: String) -> Date? {
        guard dateInput.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil,
              timeInput.range(of: #"^\d{2}:\d{2}$"#, options: .regularExpression) != nil else {
            return nil
        }
        let dParts = dateInput.split(separator: "-").compactMap { Int($0) }
        let tParts = timeInput.split(separator: ":").compactMap { Int($0) }
        guard dParts.count == 3, tParts.count == 2 else { return nil }
        var comps = DateComponents()
        comps.year = dParts[0]
        comps.month = dParts[1]
        comps.day = dParts[2]
        comps.hour = tParts[0]
        comps.minute = tParts[1]
        comps.second = 0
        let cal = PomodoroDate.calendar
        guard let date = cal.date(from: comps) else { return nil }
        let check = cal.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        guard check.year == dParts[0],
              check.month == dParts[1],
              check.day == dParts[2],
              check.hour == tParts[0],
              check.minute == tParts[1] else {
            return nil
        }
        return date
    }

    public static func validateManualSession(
        _ draft: ManualSessionDraft,
        now: Date = Date()
    ) -> Result<(start: Date, end: Date), ValidationError> {
        guard !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .failure(ValidationError("Bitte gib einen Namen für die Session ein."))
        }
        guard let start = createLocalDate(dateInput: draft.date, timeInput: draft.startTime),
              let end = createLocalDate(dateInput: draft.date, timeInput: draft.endTime) else {
            return .failure(ValidationError("Bitte nutze JJJJ-MM-TT für das Datum und HH:MM für die Uhrzeiten."))
        }
        guard end > start else {
            return .failure(ValidationError("Die Endzeit muss nach der Startzeit liegen."))
        }
        guard end <= now else {
            return .failure(ValidationError("Es können nur vergangene Sessions nachgetragen werden."))
        }
        return .success((start, end))
    }

    public static func rangeMinutes(start: Date, end: Date) -> Int {
        Int((end.timeIntervalSince(start) / 60.0).rounded())
    }

    public static func toEditDraft(session: Session) -> SessionEditDraft {
        let start = PomodoroDate.parseISO(session.startTime) ?? Date()
        let end = PomodoroDate.parseISO(session.endTime) ?? start
        let totalRange = rangeMinutes(start: start, end: end)
        let pause = max(0, totalRange - session.durationMinutes)
        return SessionEditDraft(
            title: session.title,
            date: session.date,
            startTime: PomodoroDate.formatTimeLabel(start),
            endTime: PomodoroDate.formatTimeLabel(end),
            focusMinutes: "\(session.durationMinutes)",
            pauseMinutes: "\(pause)"
        )
    }

    public static func parseMinutes(_ raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.range(of: #"^\d{1,4}$"#, options: .regularExpression) != nil else { return nil }
        return Int(trimmed)
    }

    public static func validateEdit(
        session: Session,
        draft: SessionEditDraft,
        now: Date = Date()
    ) -> Result<SessionEditResult, ValidationError> {
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            return .failure(ValidationError("Bitte gib einen Namen für die Session ein."))
        }

        let originalDraft = toEditDraft(session: session)
        let isTimeUnchanged =
            draft.date == session.date &&
            draft.startTime == originalDraft.startTime &&
            draft.endTime == originalDraft.endTime

        let startDate: Date
        let endDate: Date
        if isTimeUnchanged,
           let s = PomodoroDate.parseISO(session.startTime),
           let e = PomodoroDate.parseISO(session.endTime) {
            startDate = s
            endDate = e
        } else {
            guard let s = createLocalDate(dateInput: draft.date, timeInput: draft.startTime),
                  let sameDayEnd = createLocalDate(dateInput: draft.date, timeInput: draft.endTime) else {
                return .failure(ValidationError("Bitte nutze JJJJ-MM-TT für das Datum und HH:MM für die Uhrzeiten."))
            }
            if sameDayEnd < s {
                let nextDayKey = PomodoroDate.addDays(toDateKey: draft.date, days: 1)
                guard let nextEnd = createLocalDate(dateInput: nextDayKey, timeInput: draft.endTime) else {
                    return .failure(ValidationError("Bitte nutze JJJJ-MM-TT für das Datum und HH:MM für die Uhrzeiten."))
                }
                startDate = s
                endDate = nextEnd
            } else {
                startDate = s
                endDate = sameDayEnd
            }
        }

        let focusMin = parseMinutes(draft.focusMinutes)
        let pauseMin = parseMinutes(draft.pauseMinutes)

        if isTimeUnchanged && focusMin == session.durationMinutes && draft.pauseMinutes == originalDraft.pauseMinutes {
            return .success(SessionEditResult(
                title: title,
                date: session.date,
                startTime: session.startTime,
                endTime: session.endTime,
                durationMinutes: session.durationMinutes
            ))
        }

        guard endDate > startDate else {
            return .failure(ValidationError("Die Endzeit muss nach der Startzeit liegen."))
        }
        if !isTimeUnchanged && endDate > now {
            return .failure(ValidationError("Die Session kann nicht in der Zukunft enden."))
        }
        guard let durationMinutes = focusMin, durationMinutes >= 1 else {
            return .failure(ValidationError("Bitte gib die Lernzeit in ganzen Minuten an (mindestens 1)."))
        }
        guard let pauseMinutes = pauseMin else {
            return .failure(ValidationError("Bitte gib die Pause in ganzen Minuten an (0 für keine Pause)."))
        }

        let span = rangeMinutes(start: startDate, end: endDate)
        let spanLabel = PomodoroDate.formatMinutesLong(span)
        if pauseMinutes >= span {
            return .failure(ValidationError("Die Pause muss kürzer sein als der Zeitraum (\(spanLabel))."))
        }
        if durationMinutes > span {
            return .failure(ValidationError("Die Lernzeit kann höchstens so lang sein wie der Zeitraum (\(spanLabel))."))
        }
        if durationMinutes + pauseMinutes != span {
            return .failure(ValidationError("Lernzeit und Pause müssen zusammen den Zeitraum ergeben (\(spanLabel))."))
        }

        return .success(SessionEditResult(
            title: title,
            date: draft.date,
            startTime: isTimeUnchanged ? session.startTime : PomodoroDate.toLocalISOString(startDate),
            endTime: isTimeUnchanged ? session.endTime : PomodoroDate.toLocalISOString(endDate),
            durationMinutes: durationMinutes
        ))
    }
}
