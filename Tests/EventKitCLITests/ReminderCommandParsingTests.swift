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

    func testCompleteRejectsEmptyIds() {
        // validate() runs during parse, so calling `complete` with no --id is
        // rejected before reaching run() (exit code 2 / INVALID_ARGUMENT).
        XCTAssertThrowsError(try ReminderCompleteCommand.parse([])) { error in
            assertInvalidArgumentValidation(error)
        }
    }

    // MARK: - uncomplete

    func testUncompleteParsesMultipleIds() throws {
        let command = try ReminderUncompleteCommand.parse(["--id", "X", "--id", "Y"])
        XCTAssertEqual(command.id, ["X", "Y"])
    }

    func testUncompleteRejectsEmptyIds() {
        XCTAssertThrowsError(try ReminderUncompleteCommand.parse([])) { error in
            assertInvalidArgumentValidation(error)
        }
    }

    // MARK: - dedup shared helper

    func testDuplicateIdsCollapseToSingleDistinctId() throws {
        let command = try ReminderCompleteCommand.parse(["--id", "A", "--id", "A"])
        XCTAssertEqual(command.id.deduplicatedPreservingOrder(), ["A"])
    }

    // MARK: - Helpers

    /// Asserts the error is the validation error raised by `validate()`, i.e. an
    /// `AppError.invalidArgument` surfaced through ArgumentParser's command error.
    private func assertInvalidArgumentValidation(
        _ error: Error,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let message = ReminderCompleteCommand.message(for: error)
        XCTAssertTrue(
            message.contains("--id"),
            "Expected a validation error mentioning --id, got: \(message)",
            file: file,
            line: line
        )
    }
}
