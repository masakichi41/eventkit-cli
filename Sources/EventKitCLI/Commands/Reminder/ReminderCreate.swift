import ArgumentParser
import EventKitCore

public struct ReminderCreateCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "create",
        abstract: "Create a reminder"
    )

    @OptionGroup public var input: JSONInputOptions

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureReminderAccess()
            let decoded = try input.decode(ReminderCreateInput.self)
            let item = try ReminderService(provider: provider).create(input: decoded)
            OutputWriter.writeSuccess(item)
        }
    }
}
