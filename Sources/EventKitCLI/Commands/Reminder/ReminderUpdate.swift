import ArgumentParser
import EventKitCore

public struct ReminderUpdateCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "update",
        abstract: "Update a reminder"
    )

    @Option(name: .long, help: "Reminder ID")
    public var id: String

    @OptionGroup public var input: JSONInputOptions

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureReminderAccess()
            let patch = try input.decode(ReminderUpdatePatch.self)
            let item = try ReminderService(provider: provider).update(id: id, patch: patch)
            OutputWriter.writeSuccess(item)
        }
    }
}
