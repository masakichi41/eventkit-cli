import ArgumentParser
import EventKitCore

public struct CalendarGetCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "get",
        abstract: "Get a calendar"
    )

    @Option(name: .long, help: "Calendar ID")
    public var id: String

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureCalendarAccess()
            let item = try CalendarService(provider: provider).get(id: id)
            OutputWriter.writeSuccess(item)
        }
    }
}
