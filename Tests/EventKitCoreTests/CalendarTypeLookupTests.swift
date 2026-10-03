import EventKit
import XCTest

@testable import EventKitCore

/// Read-only checks against the real EventKit store. Skipped when the test
/// process has no calendar / reminder access (nothing is ever requested here).
final class CalendarTypeLookupTests: XCTestCase {
    private func authorizedStore() throws -> EKEventStore {
        guard #available(macOS 14.0, *),
              EKEventStore.authorizationStatus(for: .event) == .fullAccess,
              EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            throw XCTSkip("Needs full calendar and reminder access")
        }
        return EKEventStore()
    }

    func testUnknownIdResolvesToNil() {
        XCTAssertNil(EKEventStore().calendar(withIdentifier: "BOGUS-ID", for: .event))
        XCTAssertNil(EKEventStore().calendar(withIdentifier: "BOGUS-ID", for: .reminder))
    }

    func testEventCalendarIdIsNotAReminderList() throws {
        let store = try authorizedStore()
        guard let eventCalendar = store.calendars(for: .event).first else {
            throw XCTSkip("No event calendars")
        }
        let id = eventCalendar.calendarIdentifier
        XCTAssertNotNil(store.calendar(withIdentifier: id, for: .event))
        XCTAssertNil(store.calendar(withIdentifier: id, for: .reminder))
    }

    func testReminderListIdIsNotAnEventCalendar() throws {
        let store = try authorizedStore()
        guard let reminderList = store.calendars(for: .reminder).first else {
            throw XCTSkip("No reminder lists")
        }
        let id = reminderList.calendarIdentifier
        XCTAssertNotNil(store.calendar(withIdentifier: id, for: .reminder))
        XCTAssertNil(store.calendar(withIdentifier: id, for: .event))
    }
}
