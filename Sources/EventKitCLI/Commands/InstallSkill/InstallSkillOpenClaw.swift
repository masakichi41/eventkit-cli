import ArgumentParser
import EventKitCore
import Foundation

public struct InstallSkillOpenClawCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "openclaw",
        abstract: "Install the OpenClaw skill bundle for eventkit-cli"
    )

    @Option(
        name: .long,
        help: "Destination directory (default: ~/.openclaw/workspace/skills/eventkit-cli)"
    )
    public var dest: String?

    @Flag(name: .long, help: "Overwrite existing files in destination")
    public var force: Bool = false

    @Flag(name: .long, help: "Print actions without writing")
    public var dryRun: Bool = false

    public init() {}

    public mutating func run() async {
        let force = self.force
        let dryRun = self.dryRun
        let destInput = self.dest
        await CommandSupport.run {
            if force && dryRun {
                throw AppError.invalidArgument(
                    message: "--force and --dry-run cannot be combined"
                )
            }
            let runtime = SkillRuntime.openClaw
            let destURL = try SkillDestResolver.resolve(destInput, default: runtime.defaultDest)
            let result = try SkillInstaller.install(
                runtime: runtime,
                dest: destURL,
                force: force,
                dryRun: dryRun
            )
            OutputWriter.writeSuccess(result)
        }
    }
}
