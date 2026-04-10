import Foundation

public enum Priority: String, CaseIterable, Codable {
    case none
    case low
    case medium
    case high

    public init(eventKitValue: Int) {
        switch eventKitValue {
        case 1:
            self = .high
        case 5:
            self = .medium
        case 9:
            self = .low
        default:
            self = .none
        }
    }

    public init(validating rawValue: String) throws {
        guard let value = Self(rawValue: rawValue) else {
            let allowedValues = Self.allCases.map(\.rawValue).joined(separator: ", ")
            throw AppError.invalidArgument(
                message: "Priority must be one of: \(allowedValues)"
            )
        }
        self = value
    }

    public var eventKitValue: Int {
        switch self {
        case .none: return 0
        case .low: return 9
        case .medium: return 5
        case .high: return 1
        }
    }
}
