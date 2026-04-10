import ArgumentParser
import EventKitCore

public struct ReminderGetCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "get",
        abstract: "Get a reminder"
    )

    @Option(name: .long, help: "Reminder ID")
    public var id: String

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureReminderAccess()
            let item = try ReminderService(provider: provider).get(id: id)
            OutputWriter.writeSuccess(item)
        }
    }
}
