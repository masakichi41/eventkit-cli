import ArgumentParser
import EventKitCore

public struct ReminderCompleteCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "complete",
        abstract: "Mark a reminder as completed"
    )

    @Option(name: .long, help: "Reminder ID")
    public var id: String

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureReminderAccess()
            let item = try ReminderService(provider: provider).complete(id: id)
            OutputWriter.writeSuccess(item)
        }
    }
}
