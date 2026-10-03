import EventKitCore
import XCTest

@testable import EventKitCLI

final class AgendaCommandParsingTests: XCTestCase {
    func testDefaultsToTodayWithOverdueIncluded() throws {
        let command = try AgendaCommand.parse([])
        XCTAssertEqual(command.date, "today")
        XCTAssertFalse(command.noOverdue)
        XCTAssertTrue(command.calendarId.isEmpty)
        XCTAssertTrue(command.listId.isEmpty)
    }

    func testNoOverdueFlagParses() throws {
        let command = try AgendaCommand.parse(["--no-overdue"])
        XCTAssertTrue(command.noOverdue)
    }

    func testRepeatableFilters() throws {
        let command = try AgendaCommand.parse([
            "--calendar-id", "CAL_A",
            "--calendar-id", "CAL_B",
            "--list-id", "LIST_A",
        ])
        XCTAssertEqual(command.calendarId, ["CAL_A", "CAL_B"])
        XCTAssertEqual(command.listId, ["LIST_A"])
    }

    // --date is validated in run() (so failures emit the JSON error envelope),
    // therefore parsing accepts any string and resolution does the validation.
    func testParseAcceptsAnyDateString() {
        XCTAssertNoThrow(try AgendaCommand.parse(["--date", "today"]))
        XCTAssertNoThrow(try AgendaCommand.parse(["--date", "tomorrow"]))
        XCTAssertNoThrow(try AgendaCommand.parse(["--date", "2026-06-10"]))
    }

    func testDateAcceptsDashPrefixedValueWithSpace() throws {
        // Not a valid agenda date, but it must reach run() (JSON error) rather
        // than fail in the parser as an unknown option.
        let command = try AgendaCommand.parse(["--date", "-1d"])
        XCTAssertEqual(command.date, "-1d")
    }

    func testResolveIsCaseInsensitive() throws {
        let calendar = Calendar.autoupdatingCurrent
        let now = calendar.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 12))!
        XCTAssertEqual(try AgendaDate.resolve("Today", now: now).dateOnly, DateOnly(year: 2026, month: 6, day: 10))
        XCTAssertEqual(try AgendaDate.resolve("TOMORROW", now: now).dateOnly, DateOnly(year: 2026, month: 6, day: 11))
    }

    func testHelpShowsDefaultOnce() {
        let help = AgendaCommand.helpMessage()
        XCTAssertEqual(help.components(separatedBy: "default: today").count - 1, 1, help)
    }

    func testResolveAcceptsToday() {
        XCTAssertNoThrow(try AgendaDate.resolve("today"))
    }

    func testResolveAcceptsTomorrow() {
        XCTAssertNoThrow(try AgendaDate.resolve("tomorrow"))
    }

    func testResolveAcceptsExplicitDate() throws {
        let resolved = try AgendaDate.resolve("2026-06-10")
        XCTAssertEqual(resolved.dateOnly, DateOnly(year: 2026, month: 6, day: 10))
    }

    func testResolveRejectsUnknownKeywordWithInvalidArgument() {
        XCTAssertThrowsError(try AgendaDate.resolve("yesterday")) { error in
            XCTAssertEqual((error as? AppError)?.code, "INVALID_ARGUMENT")
        }
    }

    func testResolveRejectsMalformedDateWithInvalidArgument() {
        XCTAssertThrowsError(try AgendaDate.resolve("2026/06/10")) { error in
            XCTAssertEqual((error as? AppError)?.code, "INVALID_ARGUMENT")
        }
    }

    func testResolveRejectsInvalidCalendarDateWithInvalidArgument() {
        XCTAssertThrowsError(try AgendaDate.resolve("2026-13-40")) { error in
            XCTAssertEqual((error as? AppError)?.code, "INVALID_ARGUMENT")
        }
    }

    func testTomorrowIsDayAfterToday() throws {
        // Use a fixed instant so the relative keywords resolve deterministically.
        let calendar = Calendar.autoupdatingCurrent
        let now = calendar.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 12))!

        let today = try AgendaDate.resolve("today", now: now)
        let tomorrow = try AgendaDate.resolve("tomorrow", now: now)

        XCTAssertEqual(today.dateOnly, DateOnly(year: 2026, month: 6, day: 10))
        XCTAssertEqual(tomorrow.dateOnly, DateOnly(year: 2026, month: 6, day: 11))
    }

    func testDayRangeIsHalfOpenLocalMidnight() throws {
        let resolved = try AgendaDate.resolve("2026-06-10")
        let range = try resolved.dayRange()

        let calendar = Calendar.autoupdatingCurrent
        let expectedStart = calendar.date(from: DateComponents(year: 2026, month: 6, day: 10))!
        let expectedEnd = calendar.date(from: DateComponents(year: 2026, month: 6, day: 11))!

        XCTAssertEqual(range.start, expectedStart)
        XCTAssertEqual(range.end, expectedEnd)
    }
}
