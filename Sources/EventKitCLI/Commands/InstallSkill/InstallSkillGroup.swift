import ArgumentParser

public struct InstallSkillGroup: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "install-skill",
        abstract: "Install bundled agent skills",
        subcommands: [
            InstallSkillOpenClawCommand.self,
        ]
    )

    public init() {}
}
