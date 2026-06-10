import Foundation

public enum AppError: Error, Equatable {
    case invalidArgument(message: String, details: [String: String]? = nil, hint: String? = nil)
    case jsonInputInvalid(message: String, details: [String: String]? = nil, hint: String? = nil)
    case permissionDenied(message: String, details: [String: String]? = nil, hint: String? = nil)
    case notFound(message: String, details: [String: String]? = nil, hint: String? = nil)
    case alreadyExists(message: String, details: [String: String]? = nil, hint: String? = nil)
    case sourceNotWritable(message: String, details: [String: String]? = nil, hint: String? = nil)
    case dateRangeInvalid(message: String, details: [String: String]? = nil, hint: String? = nil)
    case saveFailed(message: String, details: [String: String]? = nil, hint: String? = nil)
    case ioFailed(message: String, details: [String: String]? = nil, hint: String? = nil)
    case unsupportedFeature(message: String, details: [String: String]? = nil, hint: String? = nil)
    case internalError(message: String, details: [String: String]? = nil, hint: String? = nil)

    public var code: String {
        switch self {
        case .invalidArgument: return "INVALID_ARGUMENT"
        case .jsonInputInvalid: return "JSON_INPUT_INVALID"
        case .permissionDenied: return "PERMISSION_DENIED"
        case .notFound: return "NOT_FOUND"
        case .alreadyExists: return "ALREADY_EXISTS"
        case .sourceNotWritable: return "SOURCE_NOT_WRITABLE"
        case .dateRangeInvalid: return "DATE_RANGE_INVALID"
        case .saveFailed: return "SAVE_FAILED"
        case .ioFailed: return "IO_FAILED"
        case .unsupportedFeature: return "UNSUPPORTED_FEATURE"
        case .internalError: return "INTERNAL_ERROR"
        }
    }

    public var exitCode: Int32 {
        switch self {
        case .invalidArgument, .jsonInputInvalid, .dateRangeInvalid:
            return 2
        case .permissionDenied:
            return 3
        case .notFound:
            return 4
        case .sourceNotWritable, .saveFailed, .ioFailed:
            return 5
        case .alreadyExists:
            return 7
        case .unsupportedFeature:
            return 6
        case .internalError:
            return 1
        }
    }

    public var message: String {
        switch self {
        case .invalidArgument(let message, _, _),
             .jsonInputInvalid(let message, _, _),
             .permissionDenied(let message, _, _),
             .notFound(let message, _, _),
             .alreadyExists(let message, _, _),
             .sourceNotWritable(let message, _, _),
             .dateRangeInvalid(let message, _, _),
             .saveFailed(let message, _, _),
             .ioFailed(let message, _, _),
             .unsupportedFeature(let message, _, _),
             .internalError(let message, _, _):
            return message
        }
    }

    public var details: [String: String]? {
        switch self {
        case .invalidArgument(_, let details, _),
             .jsonInputInvalid(_, let details, _),
             .permissionDenied(_, let details, _),
             .notFound(_, let details, _),
             .alreadyExists(_, let details, _),
             .sourceNotWritable(_, let details, _),
             .dateRangeInvalid(_, let details, _),
             .saveFailed(_, let details, _),
             .ioFailed(_, let details, _),
             .unsupportedFeature(_, let details, _),
             .internalError(_, let details, _):
            return details
        }
    }

    /// Explicit hint supplied at the call site, if any.
    private var explicitHint: String? {
        switch self {
        case .invalidArgument(_, _, let hint),
             .jsonInputInvalid(_, _, let hint),
             .permissionDenied(_, _, let hint),
             .notFound(_, _, let hint),
             .alreadyExists(_, _, let hint),
             .sourceNotWritable(_, _, let hint),
             .dateRangeInvalid(_, _, let hint),
             .saveFailed(_, _, let hint),
             .ioFailed(_, _, let hint),
             .unsupportedFeature(_, _, let hint),
             .internalError(_, _, let hint):
            return hint
        }
    }

    /// Per-code default hint. A self-recovery instruction an AI agent can act on
    /// without further context. Call sites may override via the `hint:` argument.
    public var defaultHint: String? {
        switch self {
        case .permissionDenied:
            return "Grant access in System Settings > Privacy & Security > Calendars / Reminders, then retry."
        case .notFound:
            return "The ID may be stale. Re-run the corresponding list command to get a fresh ID."
        case .sourceNotWritable:
            return "Re-run the list command with --writable-only and pick a writable target."
        case .dateRangeInvalid:
            return "Ensure start is earlier than end."
        case .saveFailed:
            return "Temporary EventKit failure. Retry once; if it persists, report to the user."
        case .jsonInputInvalid:
            // A field-specific hint is attached at the call site when the offending
            // field is known. Fall back to a generic instruction otherwise.
            return "Fix the input JSON so it matches the expected schema."
        case .invalidArgument, .unsupportedFeature, .alreadyExists, .ioFailed, .internalError:
            return nil
        }
    }

    /// Hint surfaced to the caller: the explicit call-site hint if present,
    /// otherwise the per-code default.
    public var hint: String? {
        explicitHint ?? defaultHint
    }
}
