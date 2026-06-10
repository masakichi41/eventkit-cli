import EventKitCore
import Foundation
import XCTest

final class TitleInputDecodingTests: XCTestCase {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONCoding.decoder.decode(T.self, from: Data(json.utf8))
    }

    func testReminderCreateInputAcceptsListTitle() throws {
        let input = try decode(ReminderCreateInput.self, #"{"title":"牛乳","listTitle":"買い物"}"#)
        XCTAssertNil(input.listId)
        XCTAssertEqual(input.listTitle, "買い物")
    }

    func testReminderCreateInputAcceptsListIdWithoutTitleField() throws {
        let input = try decode(ReminderCreateInput.self, #"{"title":"牛乳","listId":"LIST"}"#)
        XCTAssertEqual(input.listId, "LIST")
        XCTAssertNil(input.listTitle)
    }

    func testReminderCreateInputDecodesWithNeitherDestination() throws {
        // Destination presence is validated in the service layer, not at decode time.
        let input = try decode(ReminderCreateInput.self, #"{"title":"牛乳"}"#)
        XCTAssertNil(input.listId)
        XCTAssertNil(input.listTitle)
    }

    func testEventCreateInputAcceptsCalendarTitle() throws {
        let input = try decode(
            EventCreateInput.self,
            #"{"title":"会議","calendarTitle":"仕事","start":"2026-05-09T14:00:00+09:00","end":"2026-05-09T15:00:00+09:00"}"#
        )
        XCTAssertNil(input.calendarId)
        XCTAssertEqual(input.calendarTitle, "仕事")
    }

    func testReminderUpdatePatchDecodesListTitle() throws {
        let patch = try decode(ReminderUpdatePatch.self, #"{"listTitle":"買い物"}"#)
        XCTAssertEqual(patch.listTitle?.value, "買い物")
        XCTAssertNil(patch.listId)
    }

    func testEventUpdatePatchDecodesCalendarTitle() throws {
        let patch = try decode(EventUpdatePatch.self, #"{"calendarTitle":"個人"}"#)
        XCTAssertEqual(patch.calendarTitle?.value, "個人")
        XCTAssertNil(patch.calendarId)
    }
}
