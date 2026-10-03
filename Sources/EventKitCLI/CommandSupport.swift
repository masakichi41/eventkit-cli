import EventKitCore
import Foundation

enum CommandSupport {
    static func run(_ operation: () async throws -> Void) async {
        do {
            try await operation()
        } catch let error as AppError {
            OutputWriter.writeError(error)
            Foundation.exit(error.exitCode)
        } catch where PermissionErrors.isSandboxBlocked(error) {
            // An EventKit call failed because a sandbox blocked its XPC
            // connection (not a bug in eventkit): report it as a permission issue.
            let wrapped = PermissionErrors.sandboxBlocked()
            OutputWriter.writeError(wrapped)
            Foundation.exit(wrapped.exitCode)
        } catch {
            let wrapped = AppError.internalError(message: error.localizedDescription)
            OutputWriter.writeError(wrapped)
            Foundation.exit(wrapped.exitCode)
        }
    }

    /// Validates `--limit` / `--offset`. Called from `run()` (not `validate()`)
    /// so a violation is reported as a JSON `INVALID_ARGUMENT` envelope.
    static func validatePagination(limit: Int, offset: Int) throws {
        guard limit >= 0 else {
            throw AppError.invalidArgument(message: "--limit must be >= 0", details: ["option": "--limit"])
        }
        guard offset >= 0 else {
            throw AppError.invalidArgument(message: "--offset must be >= 0", details: ["option": "--offset"])
        }
    }

    /// Requires at least one repeatable `--id`.
    static func requireIds(_ ids: [String]) throws {
        guard !ids.isEmpty else {
            throw AppError.invalidArgument(message: "At least one --id is required", details: ["option": "--id"])
        }
    }

    /// Build a `resolvedRange` from two required range endpoints. Returns `nil`
    /// (so the field is omitted) when neither endpoint used a relative token.
    static func resolvedRange(start: ResolvedDateTime, end: ResolvedDateTime) -> ResolvedRange? {
        resolvedRange(start: start as ResolvedDateTime?, end: end as ResolvedDateTime?)
    }

    /// Build a `resolvedRange` from optionally-provided range endpoints (e.g.
    /// reminder `--due-start` / `--due-end`). Only sides that were provided are
    /// included, and the whole field is omitted unless at least one provided side
    /// used a relative token.
    static func resolvedRange(start: ResolvedDateTime?, end: ResolvedDateTime?) -> ResolvedRange? {
        let usedRelative = (start?.wasRelative ?? false) || (end?.wasRelative ?? false)
        guard usedRelative else { return nil }
        return ResolvedRange(
            start: start.map { DateParsing.formatDateTime($0.date) },
            end: end.map { DateParsing.formatDateTime($0.date) }
        )
    }
}
