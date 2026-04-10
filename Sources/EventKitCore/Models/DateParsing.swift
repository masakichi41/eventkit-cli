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

public struct EventDateRange: Equatable {
    public let allDay: Bool
    public let startDate: Date
    public let endDate: Date
}

public enum DateParsing {
    private static let localISOFormatter: ISO8601DateFormatter = {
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
            throw AppError.invalidArgument(message: "\(fieldName) must include a timezone offset")
        }

        guard let date = localISOFormatter.date(from: rawValue) else {
            throw AppError.invalidArgument(message: "\(fieldName) must be ISO 8601 with timezone offset")
        }

        return date
    }

    public static func parseDateValue(_ rawValue: String, fieldName: String) throws -> DateValue {
        if rawValue.contains("T") {
            return .dateTime(try parseOffsetDateTime(rawValue, fieldName: fieldName))
        }
        return .dateOnly(try parseDateOnly(rawValue, fieldName: fieldName))
    }

    public static func parseReminderDueDate(_ rawValue: String) throws -> DateValue {
        try parseDateValue(rawValue, fieldName: "dueDate")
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
        if rawValue.contains("T") {
            return .dateTime(try parseOffsetDateTime(rawValue, fieldName: "occurrenceDate"))
        }
        return .dateOnly(try parseDateOnly(rawValue, fieldName: "occurrenceDate"))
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
