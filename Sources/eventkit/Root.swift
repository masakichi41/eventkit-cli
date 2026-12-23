import ArgumentParser
import EventKitCLI

@main
struct Root: AsyncParsableCommand {
    static let version = "0.3.0"

    static let configuration = CommandConfiguration(
        commandName: "eventkit",
        abstract: "EventKit CLI for AI agents",
        version: version,
        subcommands: [
            ReminderGroup.self,
            ReminderListGroup.self,
            CalendarGroup.self,
            EventGroup.self,
            AgendaCommand.self,
            AuthGroup.self,
        ]
    )

    static func main() async {
        ResponsibleProcess.disclaimIfNeeded()
        await CLIEntry.main(Root.self)
    }
}
