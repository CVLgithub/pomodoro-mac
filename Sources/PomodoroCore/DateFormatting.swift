import Foundation

public enum PomodoroDate {
    public static var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2 // Monday
        cal.locale = Locale(identifier: "de_DE")
        cal.timeZone = TimeZone.current
        return cal
    }

    private static let germanLocale = Locale(identifier: "de_DE")

    private static let shortDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "de_DE")
        df.dateFormat = "EE, d. MMM"
        return df
    }()

    private static let fullDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "de_DE")
        df.dateFormat = "dd.MM.yyyy"
        return df
    }()

    private static let isoWithFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoBasic: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let localDateTimeFormats = [
        "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX",
        "yyyy-MM-dd'T'HH:mm:ssXXXXX",
        "yyyy-MM-dd'T'HH:mm:ss.SSS",
        "yyyy-MM-dd'T'HH:mm:ss",
        "yyyy-MM-dd'T'HH:mm"
    ]

    private static let localParsers: [DateFormatter] = localDateTimeFormats.map { format in
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone.current
        df.dateFormat = format
        return df
    }

    /// Formats a date as local ISO-8601 string with timezone offset, e.g. `2026-12-16T16:05:00+01:00`.
    public static func toLocalISOString(_ date: Date = Date(), timeZone: TimeZone = .current) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let offsetSeconds = timeZone.secondsFromGMT(for: date)
        let sign = offsetSeconds >= 0 ? "+" : "-"
        let absOffset = abs(offsetSeconds)
        let offsetHours = absOffset / 3600
        let offsetMinutes = (absOffset % 3600) / 60
        return String(
            format: "%04d-%02d-%02dT%02d:%02d:%02d%@%02d:%02d",
            c.year ?? 1970, c.month ?? 1, c.day ?? 1,
            c.hour ?? 0, c.minute ?? 0, c.second ?? 0,
            sign, offsetHours, offsetMinutes
        )
    }

    public static func parseISO(_ value: String) -> Date? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        if let d = isoWithFraction.date(from: trimmed) { return d }
        if let d = isoBasic.date(from: trimmed) { return d }
        for parser in localParsers {
            if let d = parser.date(from: trimmed) { return d }
        }
        return nil
    }

    public static func formatDateKey(_ date: Date = Date(), timeZone: TimeZone = .current) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    public static func formatDateKey(fromISO iso: String) -> String {
        if iso.count >= 10, iso.dropFirst(4).first == "-", iso.dropFirst(7).first == "-" {
            return String(iso.prefix(10))
        }
        if let date = parseISO(iso) {
            return formatDateKey(date)
        }
        return formatDateKey(Date())
    }

    public static func todayDateKey(_ now: Date = Date()) -> String {
        formatDateKey(now)
    }

    /// Parses `YYYY-MM-DD` to local noon (avoiding DST midnight jumps).
    public static func parseDateKey(_ key: String, timeZone: TimeZone = .current) -> Date? {
        let parts = key.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 12
        comps.minute = 0
        comps.second = 0
        guard let date = cal.date(from: comps) else { return nil }
        let check = cal.dateComponents([.year, .month, .day], from: date)
        guard check.year == year, check.month == month, check.day == day else { return nil }
        return date
    }

    public static func addDays(to date: Date, days: Int) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date.addingTimeInterval(Double(days) * 86400)
    }

    public static func addDays(toDateKey key: String, days: Int) -> String {
        guard let base = parseDateKey(key) else { return key }
        return formatDateKey(addDays(to: base, days: days))
    }

    public static func addSeconds(to date: Date, seconds: Int) -> Date {
        date.addingTimeInterval(TimeInterval(seconds))
    }

    public static func differenceInSeconds(future: Date, from: Date) -> Int {
        Int(future.timeIntervalSince(from).rounded())
    }

    public static func weekStart(for date: Date = Date()) -> Date {
        let cal = calendar
        let comps = cal.dateComponents([.year, .month, .day, .weekday], from: date)
        // Gregorian weekday: 1=Sun, 2=Mon..7=Sat
        let weekday = comps.weekday ?? 2
        let diff = weekday == 1 ? -6 : 2 - weekday
        let startOfDay = cal.startOfDay(for: date)
        return cal.date(byAdding: .day, value: diff, to: startOfDay) ?? startOfDay
    }

    public static func monthStart(for date: Date = Date()) -> Date {
        let cal = calendar
        let comps = cal.dateComponents([.year, .month], from: date)
        return cal.date(from: comps) ?? date
    }

    public static func monthEnd(for date: Date = Date()) -> Date {
        let cal = calendar
        let start = monthStart(for: date)
        guard let nextMonth = cal.date(byAdding: .month, value: 1, to: start) else { return date }
        return cal.date(byAdding: .day, value: -1, to: nextMonth) ?? date
    }

    /// 0 = So, 1 = Mo, 2 = Di, 3 = Mi, 4 = Do, 5 = Fr, 6 = Sa (matches JS Date.getDay()).
    public static func jsWeekday(forDateKey dateKey: String) -> Int? {
        guard let date = parseDateKey(dateKey) else { return nil }
        let gregorianWeekday = calendar.component(.weekday, from: date) // 1=Sun..7=Sat
        return gregorianWeekday - 1
    }

    public static func formatTimeLabel(_ date: Date) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    public static func formatTimeLabel(fromISO iso: String) -> String {
        if let d = parseISO(iso) {
            return formatTimeLabel(d)
        }
        return "--:--"
    }

    public static func formatShortDateLabel(_ dateKey: String) -> String {
        guard let date = parseDateKey(dateKey) else { return dateKey }
        return shortDateFormatter.string(from: date)
    }

    public static func formatFullDateLabel(_ date: Date) -> String {
        fullDateFormatter.string(from: date)
    }

    /// `mm:ss`
    public static func formatDurationClock(_ totalSeconds: Int) -> String {
        let safe = max(0, totalSeconds)
        let minutes = safe / 60
        let seconds = safe % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    /// `mm:ss` under 1 hour, `h:mm:ss` from 1 hour up.
    public static func formatElapsedClock(_ totalSeconds: Int) -> String {
        let safe = max(0, totalSeconds)
        if safe < 3600 {
            return formatDurationClock(safe)
        }
        let hours = safe / 3600
        let minutes = (safe % 3600) / 60
        let seconds = safe % 60
        return String(format: "%d:%02d:%02d", hours, minutes, seconds)
    }

    /// `6:55`
    public static func formatHoursClock(_ minutes: Int) -> String {
        let safe = max(0, minutes)
        return String(format: "%d:%02d", safe / 60, safe % 60)
    }

    /// `2 Std. 35 Min.` or `25 Min.` or `2 Std.`
    public static func formatMinutesLong(_ minutes: Int) -> String {
        let safe = max(0, minutes)
        let hours = safe / 60
        let remainder = safe % 60
        if hours == 0 {
            return "\(remainder) Min."
        }
        if remainder == 0 {
            return "\(hours) Std."
        }
        return "\(hours) Std. \(remainder) Min."
    }

    /// Validates a UUID v1–v5 userId (lowercase normalized).
    public static func validateAndNormalizeUserId(_ raw: String) throws -> String {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let pattern = #"^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$"#
        guard normalized.range(of: pattern, options: .regularExpression) != nil else {
            throw NSError(
                domain: "PomodoroCore",
                code: 1001,
                userInfo: [NSLocalizedDescriptionKey: "Bitte gib eine gültige UUID ein."]
            )
        }
        return normalized
    }
}
