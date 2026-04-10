import EventKitCore
import XCTest

final class DateParsingTests: XCTestCase {
    func testParseOffsetDateTimeRequiresOffset() throws {
        XCTAssertThrowsError(try DateParsing.parseOffsetDateTime("2026-04-08T10:00:00", fieldName: "start"))
        XCTAssertNoThrow(try DateParsing.parseOffsetDateTime("2026-04-08T10:00:00+09:00", fieldName: "start"))
    }

    func testParseDateOnly() throws {
        let dateOnly = try DateParsing.parseDateOnly("2026-04-08", fieldName: "dueDate")
        XCTAssertEqual(dateOnly.formatted(), "2026-04-08")
    }

    func testParseEventRangeForTimedEvent() throws {
        let range = try DateParsing.parseEventRange(
            start: "2026-04-08T10:00:00+09:00",
            end: "2026-04-08T11:00:00+09:00"
        )
        XCTAssertFalse(range.allDay)
        XCTAssertLessThan(range.startDate, range.endDate)
    }

    func testParseEventRangeForAllDayEvent() throws {
        // Single-day all-day event
        let range = try DateParsing.parseEventRange(start: "2026-04-08", end: "2026-04-08")
        XCTAssertTrue(range.allDay)
        XCTAssertEqual(DateParsing.formatEventStart(range.startDate, allDay: true), "2026-04-08")
        // endDate is exclusive (+1 day) before EventKit normalization.
        // After EventKit saves and reads back, it becomes inclusive.
        // This test verifies the parse round-trip without EventKit.
        XCTAssertEqual(DateParsing.formatEventEnd(range.endDate, allDay: true), "2026-04-09")

        // Multi-day all-day event
        let range2 = try DateParsing.parseEventRange(start: "2026-04-08", end: "2026-04-10")
        XCTAssertTrue(range2.allDay)
        XCTAssertEqual(DateParsing.formatEventStart(range2.startDate, allDay: true), "2026-04-08")
        XCTAssertEqual(DateParsing.formatEventEnd(range2.endDate, allDay: true), "2026-04-11")
    }

    func testParseEventRangeRejectsMixedFormats() {
        XCTAssertThrowsError(try DateParsing.parseEventRange(start: "2026-04-08", end: "2026-04-08T10:00:00+09:00"))
    }
}
