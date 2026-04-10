import EventKitCore
import XCTest

final class PriorityTests: XCTestCase {
    func testEventKitValueMapping() {
        XCTAssertEqual(Priority(eventKitValue: 0), .none)
        XCTAssertEqual(Priority(eventKitValue: 9), .low)
        XCTAssertEqual(Priority(eventKitValue: 5), .medium)
        XCTAssertEqual(Priority(eventKitValue: 1), .high)
    }

    func testCLIValueMapping() throws {
        XCTAssertEqual(try Priority(validating: "none"), .none)
        XCTAssertEqual(try Priority(validating: "low"), .low)
        XCTAssertEqual(try Priority(validating: "medium"), .medium)
        XCTAssertEqual(try Priority(validating: "high"), .high)
    }

    func testInvalidPriorityThrows() {
        XCTAssertThrowsError(try Priority(validating: "urgent"))
    }
}
