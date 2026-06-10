import ArgumentParser
import EventKitCLI

@main
struct Root: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "eventkit",
        abstract: "EventKit CLI for AI agents",
        subcommands: [
            ReminderGroup.self,
            ReminderListGroup.self,
            CalendarGroup.self,
            EventGroup.self,
            AgendaCommand.self,
            InstallSkillGroup.self,
        ]
    )
}
