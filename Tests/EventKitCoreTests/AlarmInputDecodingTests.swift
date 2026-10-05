import EventKitCore
import Foundation
import XCTest

final class AlarmInputDecodingTests: XCTestCase {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONCoding.decoder.decode(T.self, from: Data(json.utf8))
    }

    func testReminderCreateInputDecodesRelativeAndAbsoluteAlarms() throws {
        let input = try decode(ReminderCreateInput.self, #"""
        {"title":"課題","listTitle":"大学","dueDate":"2026-05-09T23:59:00+09:00",
         "alarms":[{"offsetMinutes":-1440},{"absoluteDate":"2026-05-08T21:00:00+09:00"}]}
        """#)
        XCTAssertEqual(input.alarms?.count, 2)
        XCTAssertEqual(input.alarms?[0].offsetMinutes, -1440)
        XCTAssertNil(input.alarms?[0].absoluteDate)
        XCTAssertNil(input.alarms?[1].offsetMinutes)
        XCTAssertEqual(input.alarms?[1].absoluteDate, "2026-05-08T21:00:00+09:00")
    }

    func testReminderUpdatePatchDistinguishesOmittedNullAndArray() throws {
        XCTAssertNil(try decode(ReminderUpdatePatch.self, #"{"title":"x"}"#).alarms)
        XCTAssertEqual(try decode(ReminderUpdatePatch.self, #"{"alarms":null}"#).alarms?.isNull, true)
        let replaced = try decode(ReminderUpdatePatch.self, #"{"alarms":[{"offsetMinutes":-180}]}"#)
        XCTAssertEqual(replaced.alarms?.value?.first?.offsetMinutes, -180)
    }
}
