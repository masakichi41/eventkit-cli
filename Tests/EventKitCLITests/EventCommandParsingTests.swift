import EventKitCLI
import EventKitCore
import XCTest

final class EventCommandParsingTests: XCTestCase {
    func testEventListRequiresStartAndEnd() {
        XCTAssertThrowsError(try EventListCommand.parse(["--start", "2026-04-08T10:00:00+09:00"]))
        XCTAssertThrowsError(try EventListCommand.parse(["--end", "2026-04-08T11:00:00+09:00"]))
    }

    // MARK: - negative relative tokens as space-separated values

    func testEventListAcceptsNegativeRelativeTokensWithSpace() throws {
        let command = try EventListCommand.parse(["--start", "-30d", "--end", "-1h"])
        XCTAssertEqual(command.start, "-30d")
        XCTAssertEqual(command.end, "-1h")
        // The `=` form keeps working.
        let equals = try EventListCommand.parse(["--start=-30d", "--end=today"])
        XCTAssertEqual(equals.start, "-30d")
    }

    func testFindFreeSlotsAcceptsNegativeRelativeTokensWithSpace() throws {
        let command = try EventFindFreeSlotsCommand.parse(["--start", "-2h", "--end", "+2h"])
        XCTAssertEqual(command.start, "-2h")
        XCTAssertEqual(command.end, "+2h")
    }

    func testReminderListAcceptsNegativeRelativeTokensWithSpace() throws {
        let command = try ReminderListCommand.parse(["--due-start", "-7d", "--due-end", "-1d"])
        XCTAssertEqual(command.dueStart, "-7d")
        XCTAssertEqual(command.dueEnd, "-1d")
    }

    // MARK: - create --if-duplicate

    func testEventCreateDefaultsToWarnPolicy() throws {
        let command = try EventCreateCommand.parse(["--input-json", "{}"])
        XCTAssertEqual(command.ifDuplicate, .warn)
    }

    func testEventCreateParsesSkipPolicy() throws {
        let command = try EventCreateCommand.parse(["--input-json", "{}", "--if-duplicate", "skip"])
        XCTAssertEqual(command.ifDuplicate, .skip)
    }

    func testEventCreateRejectsUnknownPolicy() {
        XCTAssertThrowsError(try EventCreateCommand.parse(["--input-json", "{}", "--if-duplicate", "nope"]))
    }
}
