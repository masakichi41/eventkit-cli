import ArgumentParser
import EventKitCore
import XCTest

@testable import EventKitCLI

/// Stand-in for the executable's `Root` (which lives in the `eventkit` target
/// and cannot be imported by tests).
private struct TestRoot: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "eventkit",
        version: "9.9.9",
        subcommands: [ReminderGroup.self, EventGroup.self, AgendaCommand.self]
    )
}

final class CLIEntryTests: XCTestCase {
    private func parseError(_ arguments: [String]) -> Error? {
        do {
            var command = try TestRoot.parseAsRoot(arguments)
            // `--help` / `help <cmd>` parse into ArgumentParser's synchronous
            // HelpCommand, whose run() throws the help request. Run only that
            // (our own commands are async and would touch EventKit).
            if !(command is AsyncParsableCommand) {
                try command.run()
            }
            return nil
        } catch {
            return error
        }
    }

    private func mapped(_ arguments: [String], file: StaticString = #filePath, line: UInt = #line) -> AppError? {
        guard let error = parseError(arguments) else {
            XCTFail("Expected a parse error for \(arguments)", file: file, line: line)
            return nil
        }
        return CLIEntry.appError(for: error, root: TestRoot.self)
    }

    func testMissingRequiredOptionIsInvalidArgumentWithOption() throws {
        let error = try XCTUnwrap(mapped(["reminder", "get"]))
        XCTAssertEqual(error.code, "INVALID_ARGUMENT")
        XCTAssertEqual(error.exitCode, 2)
        XCTAssertTrue(error.message.contains("--id"), error.message)
        XCTAssertEqual(error.details, ["option": "--id"])
        XCTAssertNotNil(error.hint)
    }

    func testUnknownOptionIsInvalidArgument() throws {
        let error = try XCTUnwrap(mapped(["reminder", "list", "--bogus"]))
        XCTAssertEqual(error.code, "INVALID_ARGUMENT")
        XCTAssertEqual(error.details, ["option": "--bogus"])
    }

    func testInvalidEnumValueIsInvalidArgument() throws {
        let error = try XCTUnwrap(mapped(["reminder", "create", "--input-json", "{}", "--if-duplicate", "nope"]))
        XCTAssertEqual(error.code, "INVALID_ARGUMENT")
        XCTAssertEqual(error.details, ["option": "--if-duplicate"])
        XCTAssertTrue(error.message.contains("nope"), error.message)
    }

    func testUnknownSubcommandIsInvalidArgument() throws {
        let error = try XCTUnwrap(mapped(["reminder", "bogus"]))
        XCTAssertEqual(error.code, "INVALID_ARGUMENT")
        XCTAssertEqual(error.details, ["argument": "bogus"])
    }

    func testMissingOptionValueIsInvalidArgument() throws {
        let error = try XCTUnwrap(mapped(["event", "list", "--start"]))
        XCTAssertEqual(error.code, "INVALID_ARGUMENT")
        XCTAssertEqual(error.details, ["option": "--start"])
    }

    func testHelpAndVersionAreCleanExits() throws {
        for arguments in [["--help"], ["--version"], ["reminder", "get", "--help"], ["help", "event"]] {
            let error = try XCTUnwrap(parseError(arguments), "\(arguments)")
            XCTAssertNil(CLIEntry.appError(for: error, root: TestRoot.self), "\(arguments) must stay text output")
        }
    }

    func testAppErrorPassesThroughUnchanged() {
        let original = AppError.notFound(message: "x")
        XCTAssertEqual(CLIEntry.appError(for: original, root: TestRoot.self), original)
    }

    // MARK: - Checks moved from validate() to run()

    func testPaginationValidationThrowsInvalidArgument() {
        XCTAssertThrowsError(try CommandSupport.validatePagination(limit: -1, offset: 0)) { error in
            XCTAssertEqual(error as? AppError, .invalidArgument(message: "--limit must be >= 0", details: ["option": "--limit"]))
        }
        XCTAssertThrowsError(try CommandSupport.validatePagination(limit: 0, offset: -1)) { error in
            XCTAssertEqual((error as? AppError)?.code, "INVALID_ARGUMENT")
        }
        XCTAssertNoThrow(try CommandSupport.validatePagination(limit: 0, offset: 0))
    }

    func testRequireIdsThrowsInvalidArgument() {
        XCTAssertThrowsError(try CommandSupport.requireIds([])) { error in
            XCTAssertEqual((error as? AppError)?.code, "INVALID_ARGUMENT")
        }
        XCTAssertNoThrow(try CommandSupport.requireIds(["A"]))
    }

    func testCommandsNoLongerRejectAtParseTime() {
        // These used to fail inside validate() (plain-text error). They now parse
        // and fail in run() so the error is a JSON envelope.
        XCTAssertNoThrow(try ReminderCompleteCommand.parse([]))
        XCTAssertNoThrow(try ReminderUncompleteCommand.parse([]))
        XCTAssertNoThrow(try EventListCommand.parse(["--start", "today", "--end", "tomorrow", "--limit=-1"]))
    }
}
