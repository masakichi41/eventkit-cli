import ArgumentParser

public struct EventGroup: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "event",
        abstract: "Manage events",
        subcommands: [
            EventListCommand.self,
            EventGetCommand.self,
            EventCreateCommand.self,
            EventUpdateCommand.self,
            EventDeleteCommand.self,
            EventFindFreeSlotsCommand.self,
        ]
    )

    public init() {}
}
