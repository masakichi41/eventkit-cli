import ArgumentParser
import EventKitCore

public struct ReminderListCreateCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "create",
        abstract: "Create a reminder list"
    )

    @OptionGroup public var input: JSONInputOptions

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureReminderAccess()
            let decoded = try input.decode(ReminderListCreateInput.self)
            let item = try ReminderListService(provider: provider).create(input: decoded)
            OutputWriter.writeSuccess(item)
        }
    }
}
