import ArgumentParser
import EventKitCore
import Foundation

public struct AgendaCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "agenda",
        abstract: "Get a day's events plus due and overdue reminders in a single call"
    )

    /// Maximum number of items returned per group. Overflow is truncated, but each
    /// group's total count is still reported so callers can detect it.
    static let itemLimit = 50

    @Option(name: .long, parsing: .unconditional, help: "Target date: YYYY-MM-DD, today, or tomorrow (keywords are case-insensitive)")
    public var date = "today"

    @Option(name: .long, help: "Filter events by calendar ID (repeatable)")
    public var calendarId: [String] = []

    @Option(name: .long, help: "Filter reminders by reminder list ID (repeatable)")
    public var listId: [String] = []

    @Flag(name: .long, help: "Exclude overdue reminders from the output")
    public var noOverdue = false

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let agendaDate = try AgendaDate.resolve(date)
            let range = try agendaDate.dayRange()

            let provider = EventStoreProvider()
            let authorization = AuthorizationService(provider: provider)
            try await authorization.ensureCalendarAccess()
            try await authorization.ensureReminderAccess()

            let eventResult = try EventService(provider: provider).list(
                start: range.start,
                end: range.end,
                calendarIds: calendarId,
                query: nil,
                limit: Self.itemLimit,
                offset: 0
            )

            let reminderResult = try await ReminderService(provider: provider).agenda(
                listIds: listId,
                rangeStart: range.start,
                rangeEnd: range.end
            )

            let dueReminders = Array(reminderResult.due.items.prefix(Self.itemLimit))
            let overdueReminders = Array(reminderResult.overdue.items.prefix(Self.itemLimit))

            let envelope = AgendaEnvelope(
                date: agendaDate.dateOnly.formatted(),
                range: .init(
                    start: DateParsing.formatDateTime(range.start),
                    end: DateParsing.formatDateTime(range.end)
                ),
                events: eventResult.items,
                eventCount: eventResult.count,
                dueReminders: dueReminders,
                dueReminderCount: reminderResult.due.count,
                overdueReminders: noOverdue ? nil : overdueReminders,
                overdueReminderCount: noOverdue ? nil : reminderResult.overdue.count
            )

            OutputWriter.writeRaw(envelope)
        }
    }
}

/// Resolves the agenda `--date` argument into a calendar day in the system local
/// timezone. Accepts `today`, `tomorrow` (case-insensitive, surrounding
/// whitespace ignored), or `YYYY-MM-DD`; anything else is an INVALID_ARGUMENT.
/// The keywords are resolved locally while `YYYY-MM-DD` reuses the shared
/// validating parser.
struct AgendaDate {
    let dateOnly: DateOnly

    static func resolve(_ rawValue: String, now: Date = Date()) throws -> AgendaDate {
        switch rawValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "today":
            guard let dateOnly = DateOnly(date: now) else {
                throw AppError.invalidArgument(message: "Failed to resolve today's date")
            }
            return AgendaDate(dateOnly: dateOnly)
        case "tomorrow":
            guard let today = DateOnly(date: now), let tomorrow = today.addingDays(1) else {
                throw AppError.invalidArgument(message: "Failed to resolve tomorrow's date")
            }
            return AgendaDate(dateOnly: tomorrow)
        default:
            return AgendaDate(dateOnly: try DateParsing.parseDateOnly(rawValue, fieldName: "date"))
        }
    }

    /// The half-open `[00:00:00, next-day 00:00:00)` range for the resolved day in
    /// the system local timezone.
    func dayRange() throws -> (start: Date, end: Date) {
        guard let start = dateOnly.startOfDay(),
              let nextDay = dateOnly.addingDays(1),
              let end = nextDay.startOfDay() else {
            throw AppError.invalidArgument(message: "date must be a valid calendar date")
        }
        return (start, end)
    }
}
