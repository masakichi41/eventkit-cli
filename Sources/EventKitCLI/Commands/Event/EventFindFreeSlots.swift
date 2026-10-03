import ArgumentParser
import EventKitCore

public struct EventFindFreeSlotsCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "find-free-slots",
        abstract: "Find free time slots in a time range"
    )

    @Option(name: .long, parsing: .unconditional, help: "Range start: ISO 8601 with offset, or a relative token (today, tomorrow, yesterday, +Nd, -Nd, +Nh, -Nh)")
    public var start: String

    @Option(name: .long, parsing: .unconditional, help: "Range end: ISO 8601 with offset, or a relative token (today, tomorrow, yesterday, +Nd, -Nd, +Nh, -Nh)")
    public var end: String

    @Option(name: .long, help: "Filter by calendar ID (repeatable)")
    public var calendarId: [String] = []

    @Option(name: .long, help: "Filter by calendar title, case-insensitive exact match (repeatable)")
    public var calendarTitle: [String] = []

    @Option(name: .long, help: "Minimum slot duration in minutes")
    public var minDuration: Int = 30

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureCalendarAccess()

            let parsedStart = try DateParsing.parseDateTimeAllowingRelative(start, fieldName: "start")
            let parsedEnd = try DateParsing.parseDateTimeAllowingRelative(end, fieldName: "end")

            let titleCalendarIds = try EventService(provider: provider)
                .eventCalendarIds(matchingTitles: calendarTitle)

            let items = try FreeSlotService(provider: provider).findFreeSlots(
                start: parsedStart.date,
                end: parsedEnd.date,
                calendarIds: calendarId + titleCalendarIds,
                minDuration: minDuration
            )

            let resolvedRange = CommandSupport.resolvedRange(start: parsedStart, end: parsedEnd)
            OutputWriter.writeList(items, count: items.count, resolvedRange: resolvedRange)
        }
    }
}
