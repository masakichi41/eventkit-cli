import ArgumentParser
import EventKitCore

public struct EventUpdateCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "update",
        abstract: "Update an event"
    )

    @Option(name: .long, help: "Event ID")
    public var id: String

    @Option(name: .long, help: "Occurrence date for recurring events")
    public var occurrenceDate: String?

    @Option(name: .long, help: "Span for recurring events: this, future")
    public var span: String = "this"

    @OptionGroup public var input: JSONInputOptions

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureCalendarAccess()
            let patch = try input.decode(EventUpdatePatch.self)
            let item = try EventService(provider: provider).update(
                id: id,
                occurrenceDate: occurrenceDate,
                patch: patch,
                span: span
            )
            OutputWriter.writeSuccess(item)
        }
    }
}
