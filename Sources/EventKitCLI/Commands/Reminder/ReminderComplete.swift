import ArgumentParser
import EventKitCore

public struct ReminderCompleteCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "complete",
        abstract: "Mark one or more reminders as completed"
    )

    @Option(name: .long, help: "Reminder ID (repeatable for batch completion)")
    public var id: [String] = []

    public init() {}

    public func validate() throws {
        guard !id.isEmpty else {
            throw AppError.invalidArgument(message: "At least one --id is required")
        }
    }

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureReminderAccess()
            let service = ReminderService(provider: provider)

            // Branch on the distinct-ID count so that repeated identical --id
            // values still produce the single-item response shape.
            let distinctIds = id.deduplicatedPreservingOrder()
            if distinctIds.count == 1 {
                let item = try service.complete(id: distinctIds[0])
                OutputWriter.writeSuccess(item)
            } else {
                let items = try service.complete(ids: distinctIds)
                OutputWriter.writeList(items, count: items.count)
            }
        }
    }
}
