import ArgumentParser
import EventKitCore
import Foundation

/// Process entry point shared by the `eventkit` executable.
///
/// ArgumentParser's default `main()` prints parse errors as plain text and exits
/// with 64. This CLI promises JSON on stdout for every failure, so parse errors
/// (missing required option, unknown option, invalid enum value, unknown
/// subcommand) are turned into an `INVALID_ARGUMENT` envelope with exit 2.
/// `--help`, `--version` and subcommand help are clean exits and keep
/// ArgumentParser's text output.
public enum CLIEntry {
    public static func main(_ root: any AsyncParsableCommand.Type, arguments: [String]? = nil) async {
        do {
            var command = try root.parseAsRoot(arguments)
            if var asyncCommand = command as? AsyncParsableCommand {
                try await asyncCommand.run()
            } else {
                try command.run()
            }
        } catch {
            guard let appError = appError(for: error, root: root) else {
                // CleanExit (help / version): let ArgumentParser print it.
                root.exit(withError: error)
            }
            OutputWriter.writeError(appError)
            Foundation.exit(appError.exitCode)
        }
    }

    /// Maps an error thrown while parsing or running a command to the JSON error
    /// to report, or `nil` for a clean exit (`--help`, `--version`, a command
    /// group invoked without a subcommand) that ArgumentParser prints as text.
    public static func appError(for error: Error, root: any ParsableCommand.Type) -> AppError? {
        if let appError = error as? AppError {
            return appError
        }
        if root.exitCode(for: error) == .success {
            return nil
        }
        let message = root.message(for: error)
        let details: ErrorDetails?
        if let option = option(in: message) {
            details = ["option": option]
        } else if let argument = unexpectedArgument(in: message) {
            details = ["argument": argument]
        } else {
            details = nil
        }
        return .invalidArgument(
            message: message,
            details: details,
            hint: "Run the command with --help to see its options."
        )
    }

    /// Extracts the value from "Unexpected argument 'foo'" (an unknown
    /// subcommand or a stray positional value).
    static func unexpectedArgument(in message: String) -> String? {
        let prefix = "Unexpected argument '"
        guard message.hasPrefix(prefix), message.hasSuffix("'") else { return nil }
        return String(message.dropFirst(prefix.count).dropLast())
    }

    /// Extracts the first long option named in an ArgumentParser message, e.g.
    /// `--id` from "Missing expected argument '--id <id>'".
    static func option(in message: String) -> String? {
        guard let range = message.range(of: #"--[A-Za-z0-9][A-Za-z0-9-]*"#, options: .regularExpression) else {
            return nil
        }
        return String(message[range])
    }
}
