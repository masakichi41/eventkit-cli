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

    func testNullTitleIsRejectedAsInvalidArgument() throws {
        let reminderPatch = try JSONCoding.decoder.decode(ReminderUpdatePatch.self, from: Data(#"{"title":null}"#.utf8))
        XCTAssertThrowsError(try Patchable.rejectNull(reminderPatch.title, field: "title")) { error in
            XCTAssertEqual(
                error as? AppError,
                .invalidArgument(message: "title cannot be null", details: ["field": "title"])
            )
        }

        let eventPatch = try JSONCoding.decoder.decode(EventUpdatePatch.self, from: Data(#"{"title":null}"#.utf8))
        XCTAssertThrowsError(try Patchable.rejectNull(eventPatch.title, field: "title")) { error in
            XCTAssertEqual((error as? AppError)?.code, "INVALID_ARGUMENT")
        }
    }

    func testOmittedOrValueTitleIsAccepted() throws {
        let omitted = try JSONCoding.decoder.decode(ReminderUpdatePatch.self, from: Data("{}".utf8))
        XCTAssertNoThrow(try Patchable.rejectNull(omitted.title, field: "title"))
        let value = try JSONCoding.decoder.decode(EventUpdatePatch.self, from: Data(#"{"title":"x"}"#.utf8))
        XCTAssertNoThrow(try Patchable.rejectNull(value.title, field: "title"))
    }

    func testTagsMissingDecodesToNil() throws {
        let patch = try JSONCoding.decoder.decode(ReminderUpdatePatch.self, from: Data("{}".utf8))
        XCTAssertNil(patch.tags)
    }

    func testTagsNullDecodesToSetNull() throws {
        let patch = try JSONCoding.decoder.decode(ReminderUpdatePatch.self, from: Data(#"{"tags":null}"#.utf8))
        XCTAssertTrue(patch.tags?.isNull == true)
        XCTAssertNil(patch.tags?.value)
    }

    func testTagsValueDecodes() throws {
        let patch = try JSONCoding.decoder.decode(ReminderUpdatePatch.self, from: Data(#"{"tags":["foo","bar"]}"#.utf8))
        XCTAssertEqual(patch.tags?.value, ["foo", "bar"])
        XCTAssertFalse(patch.tags?.isNull ?? true)
    }

    func testTagsEmptyArrayDecodes() throws {
        let patch = try JSONCoding.decoder.decode(ReminderUpdatePatch.self, from: Data(#"{"tags":[]}"#.utf8))
        XCTAssertEqual(patch.tags?.value, [])
    }

    func testEventStructuredLocationMissingDecodesToNil() throws {
        let patch = try JSONCoding.decoder.decode(EventUpdatePatch.self, from: Data("{}".utf8))
        XCTAssertNil(patch.structuredLocation)
    }

    func testEventStructuredLocationNullDecodesToSetNull() throws {
        let json = #"{"structuredLocation":null}"#
        let patch = try JSONCoding.decoder.decode(EventUpdatePatch.self, from: Data(json.utf8))
        XCTAssertTrue(patch.structuredLocation?.isNull == true)
    }

    func testEventStructuredLocationValueDecodes() throws {
        let json = #"{"structuredLocation":{"title":"Office","latitude":35.6895,"longitude":139.6917,"radius":50}}"#
        let patch = try JSONCoding.decoder.decode(EventUpdatePatch.self, from: Data(json.utf8))
        let value = patch.structuredLocation?.value
        XCTAssertEqual(value?.title, "Office")
        XCTAssertEqual(value?.latitude, 35.6895)
        XCTAssertEqual(value?.longitude, 139.6917)
        XCTAssertEqual(value?.radius, 50)
        XCTAssertNil(value?.proximity)
    }

    func testEventCreateInputDecodesStructuredLocation() throws {
        let json = """
        {
          "title": "Meeting",
          "calendarId": "cal-1",
          "start": "2026-04-20T10:00:00+09:00",
          "end": "2026-04-20T11:00:00+09:00",
          "structuredLocation": {
            "title": "Office",
            "latitude": 35.6895,
            "longitude": 139.6917
          }
        }
        """
        let input = try JSONCoding.decoder.decode(EventCreateInput.self, from: Data(json.utf8))
        XCTAssertEqual(input.structuredLocation?.title, "Office")
        XCTAssertEqual(input.structuredLocation?.latitude, 35.6895)
        XCTAssertNil(input.structuredLocation?.radius)
    }

    func testReminderLocationMissingDecodesToNil() throws {
        let patch = try JSONCoding.decoder.decode(ReminderUpdatePatch.self, from: Data("{}".utf8))
        XCTAssertNil(patch.location)
    }

    func testReminderLocationNullDecodesToSetNull() throws {
        let patch = try JSONCoding.decoder.decode(ReminderUpdatePatch.self, from: Data(#"{"location":null}"#.utf8))
        XCTAssertTrue(patch.location?.isNull == true)
    }

    func testReminderLocationValueDecodes() throws {
        let json = #"{"location":{"title":"Home","latitude":35.6895,"longitude":139.6917,"radius":100,"proximity":"enter"}}"#
        let patch = try JSONCoding.decoder.decode(ReminderUpdatePatch.self, from: Data(json.utf8))
        let value = patch.location?.value
        XCTAssertEqual(value?.title, "Home")
        XCTAssertEqual(value?.radius, 100)
        XCTAssertEqual(value?.proximity, "enter")
    }

    func testReminderCreateInputDecodesLocation() throws {
        let json = """
        {
          "title": "Buy groceries",
          "listId": "list-1",
          "location": {
            "title": "Supermarket",
            "latitude": 35.6895,
            "longitude": 139.6917,
            "proximity": "enter"
          }
        }
        """
        let input = try JSONCoding.decoder.decode(ReminderCreateInput.self, from: Data(json.utf8))
        XCTAssertEqual(input.location?.title, "Supermarket")
        XCTAssertEqual(input.location?.proximity, "enter")
    }
}
