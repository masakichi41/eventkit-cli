import EventKit
import XCTest

@testable import EventKitCore

final class AuthorizationStatusDTOTests: XCTestCase {
    func testStatusNames() {
        XCTAssertEqual(AuthorizationStatusDTO.name(for: .notDetermined), "notDetermined")
        XCTAssertEqual(AuthorizationStatusDTO.name(for: .restricted), "restricted")
        XCTAssertEqual(AuthorizationStatusDTO.name(for: .denied), "denied")
        XCTAssertEqual(AuthorizationStatusDTO.name(for: .fullAccess), "fullAccess")
        XCTAssertEqual(AuthorizationStatusDTO.name(for: .writeOnly), "writeOnly")
    }
}
