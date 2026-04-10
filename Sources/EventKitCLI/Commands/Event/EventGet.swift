import ArgumentParser
import EventKitCore

public struct EventGetCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "get",
        abstract: "Get an event"
    )

    @Option(name: .long, help: "Event ID")
    public var id: String

    @Option(name: .long, help: "Occurrence date for recurring events")
    public var occurrenceDate: String?

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureCalendarAccess()
            let item = try EventService(provider: provider).get(id: id, occurrenceDate: occurrenceDate)
            OutputWriter.writeSuccess(item)
        }
    }
}
