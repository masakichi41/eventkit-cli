import ArgumentParser

public struct ReminderListGroup: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "reminder-list",
        abstract: "Manage reminder lists",
        subcommands: [
            ReminderListListCommand.self,
        ]
    )

    public init() {}
}
