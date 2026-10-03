import EventKit
import Foundation

public struct AuthorizationService {
    public let provider: EventStoreProviding

    public init(provider: EventStoreProviding) {
        self.provider = provider
    }

    public func ensureReminderAccess() async throws {
        try await ensureAccess(
            status: EKEventStore.authorizationStatus(for: .reminder),
            entity: .reminders,
            request: provider.requestReminderAccess
        )
    }

    public func ensureCalendarAccess() async throws {
        try await ensureAccess(
            status: EKEventStore.authorizationStatus(for: .event),
            entity: .calendars,
            request: provider.requestCalendarAccess
        )
    }

    private func ensureAccess(
        status: EKAuthorizationStatus,
        entity: PermissionErrors.Entity,
        request: () async throws -> Void
    ) async throws {
        if let failure = Self.failureStatus(for: status) {
            throw PermissionErrors.error(failure, entity: entity)
        }
        guard status == .notDetermined else { return }

        // Inside a sandbox the status can read notDetermined even though the
        // launching app already has access, and the request itself may then
        // fail on the blocked XPC connection rather than on permission.
        do {
            try await request()
        } catch let error as AppError {
            throw error
        } catch where PermissionErrors.isSandboxBlocked(error) {
            throw PermissionErrors.sandboxBlocked()
        }
    }

    /// The permission failure for an authorization status, or `nil` when
    /// access is granted or still has to be requested (`notDetermined`).
    static func failureStatus(for status: EKAuthorizationStatus) -> PermissionErrors.Status? {
        switch status {
        case .notDetermined, .authorized, .fullAccess:
            return nil
        case .restricted:
            return .restricted
        case .denied:
            return .denied
        case .writeOnly:
            return .writeOnly
        @unknown default:
            return .denied
        }
    }
}
