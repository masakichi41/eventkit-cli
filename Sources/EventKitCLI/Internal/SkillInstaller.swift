import EventKitCore
import Foundation

struct SkillRuntime {
    let name: String
    let resourceSubpath: String
    let defaultDest: String

    static let openClaw = SkillRuntime(
        name: "openclaw",
        resourceSubpath: "Skills/openclaw",
        defaultDest: "~/.openclaw/workspace/skills/eventkit-cli"
    )

    static let claudeCode = SkillRuntime(
        name: "claude-code",
        resourceSubpath: "Skills/claude-code",
        defaultDest: "~/.claude/skills/eventkit-cli"
    )
}

struct SkillInstallEntry {
    let relativePath: String
    let data: Data
}

struct SkillInstallResult: Encodable {
    let runtime: String
    let installedTo: String
    let files: [String]
    let dryRun: Bool
}

enum SkillInstaller {
    static func install(
        runtime: SkillRuntime,
        dest: URL,
        force: Bool,
        dryRun: Bool
    ) throws -> SkillInstallResult {
        let entries = try loadEntries(runtime: runtime)
        let fm = FileManager.default

        if !dryRun {
            try ensureDestinationReady(at: dest, force: force, fm: fm)
            try writeEntries(entries, to: dest, fm: fm)
        }

        return SkillInstallResult(
            runtime: runtime.name,
            installedTo: dest.path,
            files: entries.map(\.relativePath).sorted(),
            dryRun: dryRun
        )
    }

    static func loadEntries(runtime: SkillRuntime) throws -> [SkillInstallEntry] {
        guard let resourceURL = Bundle.module.resourceURL else {
            throw AppError.internalError(message: "Resource bundle is not available")
        }
        let skillRoot = resourceURL.appendingPathComponent(runtime.resourceSubpath)
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: skillRoot.path, isDirectory: &isDir), isDir.boolValue else {
            throw AppError.internalError(
                message: "Bundled skill files are missing",
                details: ["expectedPath": skillRoot.path]
            )
        }
        guard let enumerator = fm.enumerator(
            at: skillRoot,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            throw AppError.internalError(message: "Failed to enumerate bundled skill files")
        }

        var entries: [SkillInstallEntry] = []
        let prefixCount = skillRoot.path.count + 1
        for case let url as URL in enumerator {
            let resourceValues = try url.resourceValues(forKeys: [.isRegularFileKey])
            guard resourceValues.isRegularFile == true else { continue }
            let data: Data
            do {
                data = try Data(contentsOf: url)
            } catch {
                throw AppError.ioFailed(
                    message: "Failed to read bundled skill file",
                    details: ["path": url.path, "reason": error.localizedDescription]
                )
            }
            let relPath = String(url.path.dropFirst(prefixCount))
            entries.append(SkillInstallEntry(relativePath: relPath, data: data))
        }
        return entries
    }

    private static func ensureDestinationReady(at dest: URL, force: Bool, fm: FileManager) throws {
        var isDir: ObjCBool = false
        let exists = fm.fileExists(atPath: dest.path, isDirectory: &isDir)
        if exists {
            if !isDir.boolValue {
                throw AppError.invalidArgument(
                    message: "Destination exists but is not a directory",
                    details: ["dest": dest.path]
                )
            }
            let contents: [String]
            do {
                contents = try fm.contentsOfDirectory(atPath: dest.path)
            } catch {
                throw AppError.ioFailed(
                    message: "Failed to inspect destination directory",
                    details: ["dest": dest.path, "reason": error.localizedDescription]
                )
            }
            if !contents.isEmpty && !force {
                throw AppError.alreadyExists(
                    message: "Destination already contains files; pass --force to overwrite",
                    details: ["dest": dest.path]
                )
            }
        } else {
            do {
                try fm.createDirectory(at: dest, withIntermediateDirectories: true)
            } catch {
                throw AppError.ioFailed(
                    message: "Failed to create destination directory",
                    details: ["dest": dest.path, "reason": error.localizedDescription]
                )
            }
        }
    }

    private static func writeEntries(
        _ entries: [SkillInstallEntry],
        to dest: URL,
        fm: FileManager
    ) throws {
        for entry in entries {
            let target = dest.appendingPathComponent(entry.relativePath)
            let parent = target.deletingLastPathComponent()
            do {
                try fm.createDirectory(at: parent, withIntermediateDirectories: true)
            } catch {
                throw AppError.ioFailed(
                    message: "Failed to create directory for skill file",
                    details: ["path": parent.path, "reason": error.localizedDescription]
                )
            }
            do {
                try entry.data.write(to: target, options: [.atomic])
            } catch {
                throw AppError.ioFailed(
                    message: "Failed to write skill file",
                    details: ["path": target.path, "reason": error.localizedDescription]
                )
            }
        }
    }
}
