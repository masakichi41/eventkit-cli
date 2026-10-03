import Foundation

public struct DateOnly: Equatable, Comparable, Codable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public static func < (lhs: DateOnly, rhs: DateOnly) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    public func formatted() -> String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public func dateComponents(timeZone: TimeZone = .autoupdatingCurrent) -> DateComponents {
        var components = DateComponents()
        components.calendar = Calendar.autoupdatingCurrent
        components.timeZone = timeZone
        components.year = year
        components.month = month
        components.day = day
        return components
    }

    public func startOfDay(in timeZone: TimeZone = .autoupdatingCurrent) -> Date? {
        var calendar = Calendar.autoupdatingCurrent
        calendar.timeZone = timeZone
        return calendar.date(from: dateComponents(timeZone: timeZone))
    }

    public func addingDays(_ days: Int, in timeZone: TimeZone = .autoupdatingCurrent) -> DateOnly? {
        guard let date = startOfDay(in: timeZone) else { return nil }
        var calendar = Calendar.autoupdatingCurrent
        calendar.timeZone = timeZone
        guard let shifted = calendar.date(byAdding: .day, value: days, to: date) else { return nil }
        return Self(date: shifted, timeZone: timeZone)
    }

    public init?(date: Date, timeZone: TimeZone = .autoupdatingCurrent) {
        var calendar = Calendar.autoupdatingCurrent
        calendar.timeZone = timeZone
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = components.year, let month = components.month, let day = components.day else {
            return nil
        }
        self.init(year: year, month: month, day: day)
    }
}

public enum DateValue: Equatable {
    case dateTime(Date)
    case dateOnly(DateOnly)
}

/// A parsed relative date token (e.g. `today`, `+3d`, `-2h`).
///
/// Tokens are resolved against an injected `now` so resolution is deterministic
/// and testable. The CLI knows the machine's real "now" even when an AI agent's
/// notion of the current date has drifted.
public enum RelativeDate: Equatable {
    case today
    case tomorrow
    case yesterday
    /// Offset in whole days relative to `now` (signed). `+Nd` / `-Nd`.
    case days(Int)
    /// Offset in whole hours relative to `now` (signed). `+Nh` / `-Nh`.
    case hours(Int)

    /// Parse a relative date token. Returns `nil` when `rawValue` is not a
    /// recognized relative token, so callers can fall back to ISO 8601 parsing.
    /// Matching is case-insensitive and surrounding whitespace is ignored.
    public static func parse(_ rawValue: String) -> RelativeDate? {
        let token = rawValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch token {
        case "today":
            return .today
        case "tomorrow":
            return .tomorrow
        case "yesterday":
            return .yesterday
        default:
            break
        }

        // +Nd / -Nd / +Nh / -Nh where N is a positive integer.
        guard let signCharacter = token.first, signCharacter == "+" || signCharacter == "-",
              let unitCharacter = token.last, unitCharacter == "d" || unitCharacter == "h" else {
            return nil
        }
        let digits = token.dropFirst().dropLast()
        guard !digits.isEmpty, digits.allSatisfy(\.isNumber), let magnitude = Int(digits), magnitude > 0 else {
            return nil
        }
        let value = signCharacter == "-" ? -magnitude : magnitude
        return unitCharacter == "d" ? .days(value) : .hours(value)
    }
}

/// Result of parsing a value that may be either a relative token or an ISO 8601 datetime.
public struct ResolvedDateTime: Equatable {
    public let date: Date
    public let wasRelative: Bool

    public init(date: Date, wasRelative: Bool) {
        self.date = date
        self.wasRelative = wasRelative
    }
}

/// Result of parsing a value that may be either a relative token, an ISO 8601
/// datetime, or a date-only value.
public struct ResolvedDateValue: Equatable {
    public let value: DateValue
    public let wasRelative: Bool

    public init(value: DateValue, wasRelative: Bool) {
        self.value = value
        self.wasRelative = wasRelative
    }
}

public struct EventDateRange: Equatable {
    public let allDay: Bool
    public let startDate: Date
    public let endDate: Date
}

public enum DateParsing {
    // ISO8601DateFormatter is thread-safe for formatting/parsing once configured,
    // but is not marked Sendable, so opt out of the global-state check.
    nonisolated(unsafe) private static let localISOFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withDashSeparatorInDate, .withColonSeparatorInTime, .withColonSeparatorInTimeZone]
        formatter.timeZone = .autoupdatingCurrent
        return formatter
    }()

    public static func parseDateOnly(_ rawValue: String, fieldName: String) throws -> DateOnly {
        let parts = rawValue.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else {
            throw AppError.invalidArgument(message: "\(fieldName) must be a date-only value in YYYY-MM-DD format")
        }

        guard let value = DateOnly(year: year, month: month, day: day).startOfDay(),
              DateOnly(date: value)?.formatted() == rawValue else {
            throw AppError.invalidArgument(message: "\(fieldName) must be a valid calendar date")
        }

        return DateOnly(year: year, month: month, day: day)
    }

    public static func parseOffsetDateTime(_ rawValue: String, fieldName: String) throws -> Date {
        guard hasExplicitOffset(rawValue) else {
            throw AppError.invalidArgument(
                message: "\(fieldName) must include a timezone offset (or use a relative token such as today, +3d, -2h)"
            )
        }

        guard let date = localISOFormatter.date(from: rawValue) else {
            throw AppError.invalidArgument(
                message: "\(fieldName) must be ISO 8601 with timezone offset (or a relative token such as today, +3d, -2h)"
            )
        }

        return date
    }

    public static func parseDateValue(_ rawValue: String, fieldName: String) throws -> DateValue {
        if rawValue.contains("T") {
            return .dateTime(try parseOffsetDateTime(rawValue, fieldName: fieldName))
        }
        return .dateOnly(try parseDateOnly(rawValue, fieldName: fieldName))
    }

    // MARK: - Relative date resolution

    /// Resolve a relative token in a datetime context.
    ///
    /// - `today`/`tomorrow`/`yesterday` resolve to the local day boundary (00:00:00).
    /// - `+Nd`/`-Nd` resolve to `now` ± N×24h (continuous offset).
    /// - `+Nh`/`-Nh` resolve to `now` ± N hours.
    public static func resolveDateTime(
        _ token: RelativeDate,
        now: Date = Date(),
        timeZone: TimeZone = .autoupdatingCurrent
    ) throws -> Date {
        var calendar = Calendar.autoupdatingCurrent
        calendar.timeZone = timeZone
        switch token {
        case .today, .tomorrow, .yesterday:
            let dayOffset = (token == .tomorrow) ? 1 : (token == .yesterday ? -1 : 0)
            let startOfToday = calendar.startOfDay(for: now)
            guard let resolved = calendar.date(byAdding: .day, value: dayOffset, to: startOfToday) else {
                throw AppError.invalidArgument(message: "Could not resolve relative date token")
            }
            return resolved
        case .days(let value):
            return now.addingTimeInterval(TimeInterval(value) * 86_400)
        case .hours(let value):
            return now.addingTimeInterval(TimeInterval(value) * 3_600)
        }
    }

    /// Resolve a relative token in a date-only context.
    ///
    /// - `today`/`tomorrow`/`yesterday` resolve to that local day's `YYYY-MM-DD`.
    /// - `+Nd`/`-Nd` resolve to that many days from today.
    /// - `+Nh`/`-Nh` are not meaningful for a date-only value and throw.
    public static func resolveDateOnly(
        _ token: RelativeDate,
        fieldName: String,
        now: Date = Date(),
        timeZone: TimeZone = .autoupdatingCurrent
    ) throws -> DateOnly {
        let dayOffset: Int
        switch token {
        case .today:
            dayOffset = 0
        case .tomorrow:
            dayOffset = 1
        case .yesterday:
            dayOffset = -1
        case .days(let value):
            dayOffset = value
        case .hours:
            throw AppError.invalidArgument(
                message: "\(fieldName): hour offsets (+Nh/-Nh) are not allowed in a date-only context"
            )
        }

        guard let today = DateOnly(date: now, timeZone: timeZone),
              let resolved = today.addingDays(dayOffset, in: timeZone) else {
            throw AppError.invalidArgument(message: "Could not resolve relative date token for \(fieldName)")
        }
        return resolved
    }

    /// Parse a value as either a relative token or an ISO 8601 datetime (offset required).
    /// Used in datetime contexts: event list / find-free-slots range, reminder due filters.
    public static func parseDateTimeAllowingRelative(
        _ rawValue: String,
        fieldName: String,
        now: Date = Date(),
        timeZone: TimeZone = .autoupdatingCurrent
    ) throws -> ResolvedDateTime {
        if let token = RelativeDate.parse(rawValue) {
            return ResolvedDateTime(date: try resolveDateTime(token, now: now, timeZone: timeZone), wasRelative: true)
        }
        return ResolvedDateTime(date: try parseOffsetDateTime(rawValue, fieldName: fieldName), wasRelative: false)
    }

    /// Parse a value as either a relative token, an ISO 8601 datetime, or a date-only value.
    /// Used in date-only-capable contexts: reminder dueDate, event start/end.
    ///
    /// Day tokens (`today`, `+Nd`, ...) always resolve to a date-only value. Hour
    /// offsets (`+Nh` / `-Nh`) resolve to a timed instant when
    /// `allowHourOffsets` is true (event start/end), and are rejected otherwise
    /// (reminder dueDate).
    public static func parseDateValueAllowingRelative(
        _ rawValue: String,
        fieldName: String,
        allowHourOffsets: Bool = false,
        now: Date = Date(),
        timeZone: TimeZone = .autoupdatingCurrent
    ) throws -> ResolvedDateValue {
        if let token = RelativeDate.parse(rawValue) {
            if allowHourOffsets, case .hours = token {
                let date = try resolveDateTime(token, now: now, timeZone: timeZone)
                return ResolvedDateValue(value: .dateTime(date), wasRelative: true)
            }
            let dateOnly = try resolveDateOnly(token, fieldName: fieldName, now: now, timeZone: timeZone)
            return ResolvedDateValue(value: .dateOnly(dateOnly), wasRelative: true)
        }
        return ResolvedDateValue(value: try parseDateValue(rawValue, fieldName: fieldName), wasRelative: false)
    }

    /// Parse a reminder `dueDate` allowing relative tokens. Relative tokens always
    /// resolve to a date-only due date (use ISO 8601 when a specific time is needed).
    public static func parseReminderDueDateAllowingRelative(
        _ rawValue: String,
        now: Date = Date(),
        timeZone: TimeZone = .autoupdatingCurrent
    ) throws -> DateValue {
        try parseDateValueAllowingRelative(rawValue, fieldName: "dueDate", now: now, timeZone: timeZone).value
    }

    public static func reminderDueDateComponents(from value: DateValue) -> DateComponents {
        switch value {
        case .dateOnly(let dateOnly):
            return dateOnly.dateComponents()
        case .dateTime(let date):
            var calendar = Calendar.autoupdatingCurrent
            calendar.timeZone = .autoupdatingCurrent
            var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
            components.calendar = calendar
            components.timeZone = .autoupdatingCurrent
            return components
        }
    }

    public static func formatReminderDueDate(_ components: DateComponents?) -> (value: String?, hasTime: Bool) {
        guard let components else { return (nil, false) }
        let hasTime = hasTimeComponents(components)
        if hasTime, let date = components.date {
            return (formatDateTime(date), true)
        }

        guard let dateOnly = dateOnly(from: components) else {
            return (nil, false)
        }

        return (dateOnly.formatted(), false)
    }

    public static func comparisonDate(forReminderDueDate components: DateComponents?) -> Date? {
        guard let components else { return nil }
        if hasTimeComponents(components) {
            return components.date
        }
        return dateOnly(from: components)?.startOfDay()
    }

    public static func parseEventRange(start rawStart: String, end rawEnd: String) throws -> EventDateRange {
        let startValue = try parseDateValue(rawStart, fieldName: "start")
        let endValue = try parseDateValue(rawEnd, fieldName: "end")
        return try eventRange(start: startValue, end: endValue)
    }

    /// Parse an event range where either side may be a relative token, an ISO 8601
    /// datetime, or a date-only value. Each token is resolved independently, then
    /// the resolved forms must agree (same-format rule) just like `parseEventRange`.
    public static func parseEventRangeAllowingRelative(
        start rawStart: String,
        end rawEnd: String,
        now: Date = Date(),
        timeZone: TimeZone = .autoupdatingCurrent
    ) throws -> EventDateRange {
        let startValue = try parseDateValueAllowingRelative(
            rawStart, fieldName: "start", allowHourOffsets: true, now: now, timeZone: timeZone
        ).value
        let endValue = try parseDateValueAllowingRelative(
            rawEnd, fieldName: "end", allowHourOffsets: true, now: now, timeZone: timeZone
        ).value
        return try eventRange(start: startValue, end: endValue)
    }

    private static func eventRange(start startValue: DateValue, end endValue: DateValue) throws -> EventDateRange {
        switch (startValue, endValue) {
        case (.dateTime(let startDate), .dateTime(let endDate)):
            guard startDate < endDate else {
                throw AppError.dateRangeInvalid(message: "start must be earlier than end")
            }
            return EventDateRange(allDay: false, startDate: startDate, endDate: endDate)
        case (.dateOnly(let startDate), .dateOnly(let endDate)):
            guard endDate >= startDate else {
                throw AppError.dateRangeInvalid(message: "end must be on or after start for all-day events")
            }
            // EventKit uses exclusive end for all-day events (day after last day at local midnight).
            // Add 1 day to convert inclusive input to exclusive endDate.
            guard let start = startDate.startOfDay(),
                  let exclusiveEndDate = endDate.addingDays(1),
                  let end = exclusiveEndDate.startOfDay() else {
                throw AppError.invalidArgument(message: "Invalid all-day event date range")
            }
            return EventDateRange(allDay: true, startDate: start, endDate: end)
        default:
            throw AppError.invalidArgument(message: "start and end must use the same format")
        }
    }

    public static func formatDateTime(_ date: Date) -> String {
        localISOFormatter.string(from: date)
    }

    public static func formatEventOccurrenceDate(startDate: Date, allDay: Bool) -> String {
        if allDay, let dateOnly = DateOnly(date: startDate) {
            return dateOnly.formatted()
        }
        return formatDateTime(startDate)
    }

    public static func formatEventStart(_ eventStart: Date, allDay: Bool) -> String {
        formatEventOccurrenceDate(startDate: eventStart, allDay: allDay)
    }

    public static func formatEventEnd(_ eventEnd: Date, allDay: Bool) -> String {
        if !allDay {
            return formatDateTime(eventEnd)
        }
        // EventKit internally converts exclusive endDate to inclusive (last day).
        // Format directly without adjustment.
        guard let dateOnly = DateOnly(date: eventEnd) else {
            return formatDateTime(eventEnd)
        }
        return dateOnly.formatted()
    }

    public static func parseOccurrenceDate(_ rawValue: String) throws -> DateValue {
        try parseDateValue(rawValue, fieldName: "occurrenceDate")
    }

    public static func datesEqual(_ lhs: Date, _ rhs: Date, tolerance: TimeInterval = 1) -> Bool {
        abs(lhs.timeIntervalSince(rhs)) < tolerance
    }

    public static func hasTimeComponents(_ components: DateComponents) -> Bool {
        components.hour != nil || components.minute != nil || components.second != nil
    }

    public static func dateOnly(from components: DateComponents) -> DateOnly? {
        guard let year = components.year, let month = components.month, let day = components.day else {
            return nil
        }
        return DateOnly(year: year, month: month, day: day)
    }

    private static func hasExplicitOffset(_ rawValue: String) -> Bool {
        let pattern = #".*(Z|[+-]\d{2}:\d{2})$"#
        return rawValue.range(of: pattern, options: .regularExpression) != nil
    }
}
