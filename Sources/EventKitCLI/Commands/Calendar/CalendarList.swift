import ArgumentParser
import EventKitCore

public struct CalendarListCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "List calendars"
    )

    @Flag(name: .long, help: "Return only writable calendars")
    public var writableOnly = false

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureCalendarAccess()
            let items = CalendarService(provider: provider).list(writableOnly: writableOnly)
            OutputWriter.writeList(items, count: items.count)
        }
    }
}
