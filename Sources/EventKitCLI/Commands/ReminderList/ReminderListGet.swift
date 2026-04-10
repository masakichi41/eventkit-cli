import ArgumentParser
import EventKitCore

public struct ReminderListGetCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "get",
        abstract: "Get a reminder list"
    )

    @Option(name: .long, help: "Reminder list ID")
    public var id: String

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureReminderAccess()
            let item = try ReminderListService(provider: provider).get(id: id)
            OutputWriter.writeSuccess(item)
        }
    }
}
