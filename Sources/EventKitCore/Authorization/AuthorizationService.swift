import EventKit
import Foundation

public struct AuthorizationService {
    public let provider: EventStoreProviding

    public init(provider: EventStoreProviding) {
        self.provider = provider
    }

    public func ensureReminderAccess() async throws {
        let status = EKEventStore.authorizationStatus(for: .reminder)
        switch status {
        case .authorized:
            return
        case .fullAccess:
            return
        case .notDetermined:
            try await provider.requestReminderAccess()
        default:
            throw AppError.permissionDenied(
                message: "Reminder access denied. Grant access in System Settings > Privacy & Security > Reminders."
            )
        }
    }

    public func ensureCalendarAccess() async throws {
        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .authorized:
            return
        case .fullAccess:
            return
        case .notDetermined:
            try await provider.requestCalendarAccess()
        default:
            throw AppError.permissionDenied(
                message: "Calendar access denied. Grant access in System Settings > Privacy & Security > Calendars."
            )
        }
    }
}
