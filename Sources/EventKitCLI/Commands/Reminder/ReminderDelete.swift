import ArgumentParser
import EventKitCore

public struct ReminderDeleteCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "delete",
        abstract: "Delete a reminder"
    )

    @Option(name: .long, help: "Reminder ID")
    public var id: String

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureReminderAccess()
            let deleted = try ReminderService(provider: provider).delete(id: id)
            OutputWriter.writeDeleted(deleted.id, item: deleted.item)
        }
    }
}
