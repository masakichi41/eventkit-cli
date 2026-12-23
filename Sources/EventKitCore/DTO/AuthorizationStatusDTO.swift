import EventKit

/// Current TCC access of eventkit. Reading it never shows a permission dialog.
public struct AuthorizationStatusDTO: Encodable, Equatable {
    public let calendars: String
    public let reminders: String

    public static func current() -> AuthorizationStatusDTO {
        AuthorizationStatusDTO(
            calendars: name(for: EKEventStore.authorizationStatus(for: .event)),
            reminders: name(for: EKEventStore.authorizationStatus(for: .reminder))
        )
    }

    static func name(for status: EKAuthorizationStatus) -> String {
        switch status {
        case .notDetermined: return "notDetermined"
        case .restricted: return "restricted"
        case .denied: return "denied"
        case .fullAccess, .authorized: return "fullAccess"
        case .writeOnly: return "writeOnly"
        @unknown default: return "unknown"
        }
    }
}
