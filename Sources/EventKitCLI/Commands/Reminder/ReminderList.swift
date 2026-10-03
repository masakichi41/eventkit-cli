import ArgumentParser
import EventKitCore

public struct ReminderListCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "List reminders"
    )

    @Option(name: .long, help: "Filter by reminder list ID (repeatable)")
    public var listId: [String] = []

    @Option(name: .long, help: "Filter by reminder list title, case-insensitive exact match (repeatable)")
    public var listTitle: [String] = []

    @Option(name: .long, help: "Filter by status: open, completed, all")
    public var status = "open"

    @Option(name: .long, help: "Search in title, notes, and URL")
    public var query: String?

    @Option(name: .long, help: "Filter by priority (repeatable): none, low, medium, high")
    public var priority: [String] = []

    @Option(name: .long, help: "Filter by tag (repeatable, AND match, no leading #)")
    public var tag: [String] = []

    @Option(name: .long, help: "Due date range start: ISO 8601 with offset, or a relative token (today, tomorrow, yesterday, +Nd, -Nd, +Nh, -Nh)")
    public var dueStart: String?

    @Option(name: .long, help: "Due date range end: ISO 8601 with offset, or a relative token (today, tomorrow, yesterday, +Nd, -Nd, +Nh, -Nh)")
    public var dueEnd: String?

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
            try await AuthorizationService(provider: provider).ensureReminderAccess()

            let parsedDueStart = try dueStart.map { try DateParsing.parseDateTimeAllowingRelative($0, fieldName: "dueStart") }
            let parsedDueEnd = try dueEnd.map { try DateParsing.parseDateTimeAllowingRelative($0, fieldName: "dueEnd") }

            let service = ReminderService(provider: provider)
            let titleListIds = try service.reminderListIds(matchingTitles: listTitle)

            let result = try await service.list(
                listIds: listId + titleListIds,
                status: status,
                query: query,
                priorities: priority,
                tags: tag,
                dueStart: parsedDueStart?.date,
                dueEnd: parsedDueEnd?.date,
                limit: limit,
                offset: offset
            )

            let hasMore = offset + result.items.count < result.count
            let resolvedRange = CommandSupport.resolvedRange(start: parsedDueStart, end: parsedDueEnd)
            OutputWriter.writeList(result.items, count: result.count, hasMore: hasMore, resolvedRange: resolvedRange)
        }
    }
}
