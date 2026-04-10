import ArgumentParser

public struct ReminderGroup: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "reminder",
        abstract: "Manage reminders",
        subcommands: [
            ReminderListCommand.self,
            ReminderGetCommand.self,
            ReminderCreateCommand.self,
            ReminderUpdateCommand.self,
            ReminderCompleteCommand.self,
            ReminderUncompleteCommand.self,
            ReminderDeleteCommand.self,
        ]
    )

    public init() {}
}
