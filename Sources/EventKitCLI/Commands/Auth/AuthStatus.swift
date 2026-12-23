import ArgumentParser
import EventKitCore

public struct AuthStatusCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "status",
        abstract: "Show Calendar / Reminders access without requesting it"
    )

    public init() {}

    public mutating func run() async {
        OutputWriter.writeSuccess(AuthorizationStatusDTO.current())
    }
}
