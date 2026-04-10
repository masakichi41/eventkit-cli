import ArgumentParser
import EventKitCore

public struct ReminderListListCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "List reminder lists"
    )

    @Flag(name: .long, help: "Include source discovery information")
    public var includeSources = false

    @Flag(name: .long, help: "Return only writable reminder lists")
    public var writableOnly = false

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureReminderAccess()
            let response = ReminderListService(provider: provider).list(
                writableOnly: writableOnly,
                includeSources: includeSources
            )
            OutputWriter.writeRaw(response)
        }
    }
}
