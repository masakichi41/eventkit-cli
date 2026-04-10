import EventKitCore
import XCTest

final class PatchableTests: XCTestCase {
    func testMissingFieldDecodesToNil() throws {
        let patch = try JSONCoding.decoder.decode(ReminderUpdatePatch.self, from: Data("{}".utf8))
        XCTAssertNil(patch.title)
    }

    func testNullFieldDecodesToSetNull() throws {
        let patch = try JSONCoding.decoder.decode(ReminderUpdatePatch.self, from: Data(#"{"title":null}"#.utf8))
        XCTAssertTrue(patch.title?.isNull == true)
        XCTAssertNil(patch.title?.value)
    }

    func testValueFieldDecodesToSetValue() throws {
        let patch = try JSONCoding.decoder.decode(ReminderUpdatePatch.self, from: Data(#"{"title":"hello"}"#.utf8))
        XCTAssertEqual(patch.title?.value, "hello")
        XCTAssertFalse(patch.title?.isNull ?? true)
    }
}
