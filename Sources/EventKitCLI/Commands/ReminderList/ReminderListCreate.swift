import ArgumentParser
import EventKitCore

public struct ReminderListCreateCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "create",
        abstract: "Create a reminder list",
        discussion: """
        Pass the body as JSON via one of --input-json / --input-file / --input-stdin.

        Required field: title.

        Minimal JSON:
          {"title": "Groceries"}

        With an explicit source:
          {"title": "Groceries", "sourceId": "SOURCE_ID"}

        Field notes:
          sourceId   Optional. Omit to use the default source for new reminders. To choose a
                     source, run `eventkit reminder-list list --include-sources` and use a
                     source id whose isWritable is true.
        """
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
