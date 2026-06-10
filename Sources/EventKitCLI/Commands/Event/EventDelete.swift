import ArgumentParser
import EventKitCore

public struct EventDeleteCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "delete",
        abstract: "Delete an event"
    )

    @Option(name: .long, help: "Event ID")
    public var id: String

    @Option(name: .long, help: "Occurrence date for recurring events")
    public var occurrenceDate: String?

    @Option(name: .long, help: "Span for recurring events: this, future")
    public var span: String = "this"

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureCalendarAccess()
            let deleted = try EventService(provider: provider).delete(id: id, occurrenceDate: occurrenceDate, span: span)
            OutputWriter.writeDeleted(deleted.id, item: deleted.item)
        }
    }
}
