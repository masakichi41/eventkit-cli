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
}
