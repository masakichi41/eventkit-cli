import ArgumentParser

public struct CalendarGroup: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "calendar",
        abstract: "Manage calendars",
        subcommands: [
            CalendarListCommand.self,
            CalendarGetCommand.self,
        ]
    )

    public init() {}
}
