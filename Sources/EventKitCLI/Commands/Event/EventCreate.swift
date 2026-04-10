import ArgumentParser
import EventKitCore

public struct EventCreateCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "create",
        abstract: "Create an event"
    )

    @OptionGroup public var input: JSONInputOptions

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureCalendarAccess()
            let decoded = try input.decode(EventCreateInput.self)
            let item = try EventService(provider: provider).create(input: decoded)
            OutputWriter.writeSuccess(item)
        }
    }
}
