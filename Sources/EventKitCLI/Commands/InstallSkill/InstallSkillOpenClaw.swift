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
            let destURL = try Self.resolveDest(destInput)
            let result = try SkillInstaller.installOpenClaw(
                dest: destURL,
                force: force,
                dryRun: dryRun
            )
            OutputWriter.writeSuccess(result)
        }
    }

    static func resolveDest(_ raw: String?) throws -> URL {
        let raw = raw ?? "~/.openclaw/workspace/skills/eventkit-cli"
        if raw.isEmpty {
            throw AppError.invalidArgument(message: "--dest must not be empty")
        }
        let expanded = try expandTilde(raw)
        return URL(fileURLWithPath: expanded).standardizedFileURL
    }

    private static func expandTilde(_ path: String) throws -> String {
        if path == "~" {
            return try home()
        }
        if path.hasPrefix("~/") {
            let rest = String(path.dropFirst(2))
            return (try home() as NSString).appendingPathComponent(rest)
        }
        if path.hasPrefix("~") {
            throw AppError.invalidArgument(
                message: "'~user' style paths are not supported; use an absolute path"
            )
        }
        return path
    }

    private static func home() throws -> String {
        guard let home = ProcessInfo.processInfo.environment["HOME"], !home.isEmpty else {
            throw AppError.invalidArgument(
                message: "HOME is not set; cannot expand '~/'"
            )
        }
        return home
    }
}
