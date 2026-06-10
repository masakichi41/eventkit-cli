import EventKitCore
import Foundation
import XCTest

final class DuplicateMatcherTests: XCTestCase {
    // MARK: - Title normalization

    func testTitlesMatchIgnoresSurroundingWhitespace() {
        XCTAssertTrue(DuplicateMatcher.titlesMatch("Buy milk", "  Buy milk  "))
        XCTAssertTrue(DuplicateMatcher.titlesMatch("\tBuy milk\n", "Buy milk"))
    }

    func testTitlesMatchIsCaseInsensitive() {
        XCTAssertTrue(DuplicateMatcher.titlesMatch("buy MILK", "Buy Milk"))
    }

    func testTitlesMatchCombinesTrimAndCase() {
        XCTAssertTrue(DuplicateMatcher.titlesMatch("  WEEKLY sync ", "weekly Sync"))
    }

    func testTitlesDoNotMatchOnDifferentText() {
        XCTAssertFalse(DuplicateMatcher.titlesMatch("Buy milk", "Buy bread"))
    }

    func testInternalWhitespaceIsSignificant() {
        // Only surrounding whitespace is trimmed; internal spacing differences
        // are treated as distinct titles.
        XCTAssertFalse(DuplicateMatcher.titlesMatch("Buy  milk", "Buy milk"))
    }

    // MARK: - Reminder due-date matching

    func testDueDatesMatchWhenBothNil() {
        XCTAssertTrue(DuplicateMatcher.dueDatesMatch(nil, nil))
    }

    func testDueDatesDoNotMatchWhenOneNil() {
        let dateOnly = DateValue.dateOnly(DateOnly(year: 2026, month: 6, day: 10))
        XCTAssertFalse(DuplicateMatcher.dueDatesMatch(dateOnly, nil))
        XCTAssertFalse(DuplicateMatcher.dueDatesMatch(nil, dateOnly))
    }

    func testEqualDateOnlyDueDatesMatch() {
        let a = DateValue.dateOnly(DateOnly(year: 2026, month: 6, day: 10))
        let b = DateValue.dateOnly(DateOnly(year: 2026, month: 6, day: 10))
        XCTAssertTrue(DuplicateMatcher.dueDatesMatch(a, b))
    }

    func testDifferentDateOnlyDueDatesDoNotMatch() {
        let a = DateValue.dateOnly(DateOnly(year: 2026, month: 6, day: 10))
        let b = DateValue.dateOnly(DateOnly(year: 2026, month: 6, day: 11))
        XCTAssertFalse(DuplicateMatcher.dueDatesMatch(a, b))
    }

    func testDateOnlyAndDateTimeAreDistinct() {
        // A date-only due date must not be considered the same as a timed due
        // date even if they fall on the same calendar day.
        let dateOnly = DateValue.dateOnly(DateOnly(year: 2026, month: 6, day: 10))
        let timed = DateValue.dateTime(Date(timeIntervalSince1970: 1_780_000_000))
        XCTAssertFalse(DuplicateMatcher.dueDatesMatch(dateOnly, timed))
    }

    func testEqualDateTimeDueDatesMatch() {
        let date = Date(timeIntervalSince1970: 1_780_000_000)
        XCTAssertTrue(DuplicateMatcher.dueDatesMatch(.dateTime(date), .dateTime(date)))
    }

    func testDateTimeDueDatesWithinToleranceMatch() {
        let date = Date(timeIntervalSince1970: 1_780_000_000)
        let nearlySame = date.addingTimeInterval(0.4)
        XCTAssertTrue(DuplicateMatcher.dueDatesMatch(.dateTime(date), .dateTime(nearlySame)))
    }

    func testDateTimeDueDatesAtDifferentInstantsDoNotMatch() {
        let date = Date(timeIntervalSince1970: 1_780_000_000)
        let later = date.addingTimeInterval(60)
        XCTAssertFalse(DuplicateMatcher.dueDatesMatch(.dateTime(date), .dateTime(later)))
    }

    // MARK: - dueDateValue(from:) — components -> DateValue

    func testDueDateValueIsNilForNilComponents() {
        XCTAssertNil(DuplicateMatcher.dueDateValue(from: nil))
    }

    func testDueDateValueClassifiesDateOnlyComponents() {
        let components = DateOnly(year: 2026, month: 6, day: 10).dateComponents()
        XCTAssertEqual(
            DuplicateMatcher.dueDateValue(from: components),
            .dateOnly(DateOnly(year: 2026, month: 6, day: 10))
        )
    }

    func testDueDateValueClassifiesTimedComponentsAsDateTime() {
        let date = Date(timeIntervalSince1970: 1_780_000_000)
        let components = DateParsing.reminderDueDateComponents(from: .dateTime(date))
        guard case .dateTime? = DuplicateMatcher.dueDateValue(from: components) else {
            return XCTFail("Expected timed components to map to .dateTime")
        }
    }

    func testTimedComponentsAndDateOnlyComponentsSameDayAreNotDuplicates() {
        // End-to-end on the components classifier: same day, one timed one not.
        let dateOnlyComponents = DateOnly(year: 2026, month: 6, day: 10).dateComponents()
        let timedDate = DateOnly(year: 2026, month: 6, day: 10).startOfDay()!.addingTimeInterval(9 * 3600)
        let timedComponents = DateParsing.reminderDueDateComponents(from: .dateTime(timedDate))
        XCTAssertFalse(
            DuplicateMatcher.dueDatesMatch(
                DuplicateMatcher.dueDateValue(from: dateOnlyComponents),
                DuplicateMatcher.dueDateValue(from: timedComponents)
            )
        )
    }

    // MARK: - Event endpoint matching

    func testEventDatesMatchAtSameInstant() {
        let date = Date(timeIntervalSince1970: 1_780_000_000)
        XCTAssertTrue(DuplicateMatcher.eventDatesMatch(date, date))
    }

    func testEventDatesDoNotMatchWhenEitherNil() {
        let date = Date(timeIntervalSince1970: 1_780_000_000)
        XCTAssertFalse(DuplicateMatcher.eventDatesMatch(date, nil))
        XCTAssertFalse(DuplicateMatcher.eventDatesMatch(nil, date))
        XCTAssertFalse(DuplicateMatcher.eventDatesMatch(nil, nil))
    }

    func testEventDatesDoNotMatchAtDifferentInstants() {
        let date = Date(timeIntervalSince1970: 1_780_000_000)
        XCTAssertFalse(DuplicateMatcher.eventDatesMatch(date, date.addingTimeInterval(60)))
    }
}
