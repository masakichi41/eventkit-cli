import Foundation

public enum AppError: Error, Equatable {
    case invalidArgument(message: String, details: [String: String]? = nil)
    case jsonInputInvalid(message: String, details: [String: String]? = nil)
    case permissionDenied(message: String, details: [String: String]? = nil)
    case notFound(message: String, details: [String: String]? = nil)
    case alreadyExists(message: String, details: [String: String]? = nil)
    case sourceNotWritable(message: String, details: [String: String]? = nil)
    case dateRangeInvalid(message: String, details: [String: String]? = nil)
    case saveFailed(message: String, details: [String: String]? = nil)
    case ioFailed(message: String, details: [String: String]? = nil)
    case unsupportedFeature(message: String, details: [String: String]? = nil)
    case internalError(message: String, details: [String: String]? = nil)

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
        case .invalidArgument(let message, _),
             .jsonInputInvalid(let message, _),
             .permissionDenied(let message, _),
             .notFound(let message, _),
             .alreadyExists(let message, _),
             .sourceNotWritable(let message, _),
             .dateRangeInvalid(let message, _),
             .saveFailed(let message, _),
             .ioFailed(let message, _),
             .unsupportedFeature(let message, _),
             .internalError(let message, _):
            return message
        }
    }

    public var details: [String: String]? {
        switch self {
        case .invalidArgument(_, let details),
             .jsonInputInvalid(_, let details),
             .permissionDenied(_, let details),
             .notFound(_, let details),
             .alreadyExists(_, let details),
             .sourceNotWritable(_, let details),
             .dateRangeInvalid(_, let details),
             .saveFailed(_, let details),
             .ioFailed(_, let details),
             .unsupportedFeature(_, let details),
             .internalError(_, let details):
            return details
        }
    }
}
