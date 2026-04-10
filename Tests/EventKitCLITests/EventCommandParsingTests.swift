import EventKitCLI
import XCTest

final class EventCommandParsingTests: XCTestCase {
    func testEventListRequiresStartAndEnd() {
        XCTAssertThrowsError(try EventListCommand.parse(["--start", "2026-04-08T10:00:00+09:00"]))
        XCTAssertThrowsError(try EventListCommand.parse(["--end", "2026-04-08T11:00:00+09:00"]))
    }

    func testEventListRejectsNegativePagination() {
        var command = EventListCommand()
        command.start = "2026-04-08T10:00:00+09:00"
        command.end = "2026-04-08T11:00:00+09:00"
        command.limit = -1
        XCTAssertThrowsError(try command.validate())
    }
}
