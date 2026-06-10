import EventKitCore
import Foundation

enum CommandSupport {
    static func run(_ operation: () async throws -> Void) async {
        do {
            try await operation()
        } catch let error as AppError {
            OutputWriter.writeError(error)
            Foundation.exit(error.exitCode)
        } catch {
            let wrapped = AppError.internalError(message: error.localizedDescription)
            OutputWriter.writeError(wrapped)
            Foundation.exit(wrapped.exitCode)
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
