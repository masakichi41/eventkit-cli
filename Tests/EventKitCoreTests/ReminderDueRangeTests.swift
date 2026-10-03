import XCTest

@testable import EventKitCore

/// `reminder list --due-start / --due-end` is the half-open range [start, end).
final class ReminderDueRangeTests: XCTestCase {
    private let calendar = Calendar.autoupdatingCurrent

    private func midnight(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d))!
    }

    private func dateOnly(_ y: Int, _ m: Int, _ d: Int) -> DateComponents {
        DateOnly(year: y, month: m, day: d).dateComponents()
    }

    private func timed(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ mi: Int = 0) -> DateComponents {
        let date = calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: mi))!
        return DateParsing.reminderDueDateComponents(from: .dateTime(date))
    }

    private var today: Date { midnight(2026, 6, 10) }
    private var tomorrow: Date { midnight(2026, 6, 11) }

    func testTodayToTomorrowMatchesOnlyToday() {
        XCTAssertTrue(ReminderService.dueDate(dateOnly(2026, 6, 10), isWithin: today, tomorrow))
        XCTAssertTrue(ReminderService.dueDate(timed(2026, 6, 10, 23, 59), isWithin: today, tomorrow))
        // Date-only reminder due tomorrow sits exactly on the exclusive end.
        XCTAssertFalse(ReminderService.dueDate(dateOnly(2026, 6, 11), isWithin: today, tomorrow))
        XCTAssertFalse(ReminderService.dueDate(timed(2026, 6, 11, 0, 0), isWithin: today, tomorrow))
        XCTAssertFalse(ReminderService.dueDate(dateOnly(2026, 6, 9), isWithin: today, tomorrow))
    }

    func testStartIsInclusive() {
        XCTAssertTrue(ReminderService.dueDate(timed(2026, 6, 10, 0, 0), isWithin: today, nil))
        XCTAssertTrue(ReminderService.dueDate(dateOnly(2026, 6, 10), isWithin: today, nil))
    }

    func testEndOnlyIsExclusive() {
        XCTAssertTrue(ReminderService.dueDate(dateOnly(2026, 6, 10), isWithin: nil, tomorrow))
        XCTAssertFalse(ReminderService.dueDate(dateOnly(2026, 6, 11), isWithin: nil, tomorrow))
    }

    func testNoDueDateIsExcludedOnlyWhenFiltering() {
        XCTAssertFalse(ReminderService.dueDate(nil, isWithin: today, tomorrow))
        XCTAssertTrue(ReminderService.dueDate(nil, isWithin: nil, nil))
    }
}
