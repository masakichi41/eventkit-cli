import EventKitCore
import XCTest

final class AppErrorTests: XCTestCase {
    func testExitCodeMapping() {
        XCTAssertEqual(AppError.invalidArgument(message: "x").exitCode, 2)
        XCTAssertEqual(AppError.jsonInputInvalid(message: "x").exitCode, 2)
        XCTAssertEqual(AppError.permissionDenied(message: "x").exitCode, 3)
        XCTAssertEqual(AppError.notFound(message: "x").exitCode, 4)
        XCTAssertEqual(AppError.saveFailed(message: "x").exitCode, 5)
        XCTAssertEqual(AppError.sourceNotWritable(message: "x").exitCode, 5)
        XCTAssertEqual(AppError.unsupportedFeature(message: "x").exitCode, 6)
        XCTAssertEqual(AppError.internalError(message: "x").exitCode, 1)
    }

    func testCodeMapping() {
        XCTAssertEqual(AppError.invalidArgument(message: "x").code, "INVALID_ARGUMENT")
        XCTAssertEqual(AppError.permissionDenied(message: "x").code, "PERMISSION_DENIED")
        XCTAssertEqual(AppError.notFound(message: "x").code, "NOT_FOUND")
        XCTAssertEqual(AppError.saveFailed(message: "x").code, "SAVE_FAILED")
        XCTAssertEqual(AppError.internalError(message: "x").code, "INTERNAL_ERROR")
    }

    func testDefaultHintByCode() {
        XCTAssertEqual(
            AppError.permissionDenied(message: "x").hint,
            "Grant access in System Settings > Privacy & Security > Calendars / Reminders, then retry."
        )
        XCTAssertEqual(
            AppError.notFound(message: "x").hint,
            "The ID may be stale. Re-run the corresponding list command to get a fresh ID."
        )
        XCTAssertEqual(
            AppError.sourceNotWritable(message: "x").hint,
            "Re-run the list command with --writable-only and pick a writable target."
        )
        XCTAssertEqual(AppError.dateRangeInvalid(message: "x").hint, "Ensure start is earlier than end.")
        XCTAssertEqual(
            AppError.saveFailed(message: "x").hint,
            "Temporary EventKit failure. Retry once; if it persists, report to the user."
        )
    }

    func testNoDefaultHintForGenericArgumentErrors() {
        XCTAssertNil(AppError.invalidArgument(message: "x").hint)
        XCTAssertNil(AppError.unsupportedFeature(message: "x").hint)
        XCTAssertNil(AppError.internalError(message: "x").hint)
    }

    func testExplicitHintOverridesDefault() {
        let error = AppError.notFound(message: "x", hint: "custom hint")
        XCTAssertEqual(error.hint, "custom hint")
    }

    func testExplicitHintOnCodeWithoutDefault() {
        let error = AppError.invalidArgument(message: "x", hint: "do this")
        XCTAssertEqual(error.hint, "do this")
    }

    func testMessageDetailsCodeUnchangedByHintAddition() {
        // The existing message/code/details contract must not shift.
        let error = AppError.jsonInputInvalid(
            message: "Missing required field: title",
            details: ["field": "title"],
            hint: "Fix the field 'title' in the input JSON."
        )
        XCTAssertEqual(error.code, "JSON_INPUT_INVALID")
        XCTAssertEqual(error.message, "Missing required field: title")
        XCTAssertEqual(error.details, ["field": "title"])
        XCTAssertEqual(error.exitCode, 2)
    }
}
