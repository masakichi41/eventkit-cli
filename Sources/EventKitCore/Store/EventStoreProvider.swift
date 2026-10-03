import EventKit
import Foundation

public protocol EventStoreProviding {
    var store: EKEventStore { get }
    func requestReminderAccess() async throws
    func requestCalendarAccess() async throws
}

public final class EventStoreProvider: EventStoreProviding {
    public let store: EKEventStore

    public init(store: EKEventStore = EKEventStore()) {
        self.store = store
    }

    public func requestReminderAccess() async throws {
        let granted = try await requestAccess(entityType: .reminder)
        guard granted else {
            throw PermissionErrors.error(.notGranted, entity: .reminders)
        }
    }

    public func requestCalendarAccess() async throws {
        let granted = try await requestAccess(entityType: .event)
        guard granted else {
            throw PermissionErrors.error(.notGranted, entity: .calendars)
        }
    }

    private func requestAccess(entityType: EKEntityType) async throws -> Bool {
        if #available(macOS 14.0, *) {
            switch entityType {
            case .event:
                return try await store.requestFullAccessToEvents()
            case .reminder:
                return try await store.requestFullAccessToReminders()
            @unknown default:
                return false
            }
        }

        return try await withCheckedThrowingContinuation { continuation in
            store.requestAccess(to: entityType) { granted, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: granted)
                }
            }
        }
    }
}
