import ArgumentParser
import EventKitCLI
import EventKitCore
import XCTest

final class ReminderCommandParsingTests: XCTestCase {
    // MARK: - complete

    func testCompleteParsesSingleId() throws {
        let command = try ReminderCompleteCommand.parse(["--id", "A"])
        XCTAssertEqual(command.id, ["A"])
    }

    func testCompleteParsesMultipleIds() throws {
        let command = try ReminderCompleteCommand.parse(["--id", "A", "--id", "B", "--id", "C"])
        XCTAssertEqual(command.id, ["A", "B", "C"])
    }

    func testCompletePreservesDuplicateIdsAtParseTime() throws {
        // Dedup happens in the command/service, not at parse time.
        let command = try ReminderCompleteCommand.parse(["--id", "A", "--id", "A"])
        XCTAssertEqual(command.id, ["A", "A"])
    }

    // MARK: - uncomplete

    func testUncompleteParsesMultipleIds() throws {
        let command = try ReminderUncompleteCommand.parse(["--id", "X", "--id", "Y"])
        XCTAssertEqual(command.id, ["X", "Y"])
    }

    // MARK: - create --if-duplicate

    func testCreateDefaultsToWarnPolicy() throws {
        let command = try ReminderCreateCommand.parse(["--input-json", "{}"])
        XCTAssertEqual(command.ifDuplicate, .warn)
    }

    func testCreateParsesWarnPolicy() throws {
        let command = try ReminderCreateCommand.parse(["--input-json", "{}", "--if-duplicate", "warn"])
        XCTAssertEqual(command.ifDuplicate, .warn)
    }

    func testCreateParsesSkipPolicy() throws {
        let command = try ReminderCreateCommand.parse(["--input-json", "{}", "--if-duplicate", "skip"])
        XCTAssertEqual(command.ifDuplicate, .skip)
    }

    func testCreateRejectsUnknownPolicy() {
        XCTAssertThrowsError(try ReminderCreateCommand.parse(["--input-json", "{}", "--if-duplicate", "bogus"]))
    }

    // MARK: - dedup shared helper

    func testDuplicateIdsCollapseToSingleDistinctId() throws {
        let command = try ReminderCompleteCommand.parse(["--id", "A", "--id", "A"])
        XCTAssertEqual(command.id.deduplicatedPreservingOrder(), ["A"])
    }
}
