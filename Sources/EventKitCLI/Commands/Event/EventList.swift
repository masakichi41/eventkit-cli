import ArgumentParser
import EventKitCore

public struct EventListCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "List events in a required time range"
    )

    @Option(name: .long, help: "Range start: ISO 8601 with offset, or a relative token (today, tomorrow, yesterday, +Nd, -Nd, +Nh, -Nh)")
    public var start: String

    @Option(name: .long, help: "Range end: ISO 8601 with offset, or a relative token (today, tomorrow, yesterday, +Nd, -Nd, +Nh, -Nh)")
    public var end: String

    @Option(name: .long, help: "Filter by calendar ID (repeatable)")
    public var calendarId: [String] = []

    @Option(name: .long, help: "Filter by calendar title, case-insensitive exact match (repeatable)")
    public var calendarTitle: [String] = []

    @Option(name: .long, help: "Search in title, notes, and location")
    public var query: String?

    @Option(name: .long, help: "Maximum number of items to return")
    public var limit = 10

    @Option(name: .long, help: "Number of items to skip")
    public var offset = 0

    public init() {}

    public func validate() throws {
        guard limit >= 0 else {
            throw AppError.invalidArgument(message: "--limit must be >= 0")
        }
        guard offset >= 0 else {
            throw AppError.invalidArgument(message: "--offset must be >= 0")
        }
    }

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureCalendarAccess()

            let parsedStart = try DateParsing.parseDateTimeAllowingRelative(start, fieldName: "start")
            let parsedEnd = try DateParsing.parseDateTimeAllowingRelative(end, fieldName: "end")

            let service = EventService(provider: provider)
            let titleCalendarIds = try service.eventCalendarIds(matchingTitles: calendarTitle)

            let result = try service.list(
                start: parsedStart.date,
                end: parsedEnd.date,
                calendarIds: calendarId + titleCalendarIds,
                query: query,
                limit: limit,
                offset: offset
            )

            let hasMore = offset + result.items.count < result.count
            let resolvedRange = CommandSupport.resolvedRange(start: parsedStart, end: parsedEnd)
            OutputWriter.writeList(result.items, count: result.count, hasMore: hasMore, resolvedRange: resolvedRange)
        }
    }
}
