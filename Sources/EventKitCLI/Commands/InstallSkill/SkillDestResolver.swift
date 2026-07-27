import EventKitCore
import Foundation

enum SkillDestResolver {
    static func resolve(_ raw: String?, default defaultDest: String) throws -> URL {
        let raw = raw ?? defaultDest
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
