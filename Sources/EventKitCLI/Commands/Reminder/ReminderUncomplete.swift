import ArgumentParser
import EventKitCore

public struct ReminderUncompleteCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "uncomplete",
        abstract: "Mark a reminder as not completed"
    )

    @Option(name: .long, help: "Reminder ID")
    public var id: String

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureReminderAccess()
            let item = try ReminderService(provider: provider).uncomplete(id: id)
            OutputWriter.writeSuccess(item)
        }
    }
}
