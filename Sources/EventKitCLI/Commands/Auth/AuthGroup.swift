import ArgumentParser

public struct AuthGroup: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "auth",
        abstract: "Check Calendar / Reminders access",
        subcommands: [
            AuthStatusCommand.self,
        ]
    )

    public init() {}
}
