import EventKitCore
import XCTest

final class DecodingErrorMapperTests: XCTestCase {
    // Decoding through the real input models exercises the same DecodingError
    // shapes the CLI hits at runtime.

    private func decodeReminderCreate(_ json: String) -> AppError? {
        do {
            _ = try JSONCoding.decoder.decode(ReminderCreateInput.self, from: Data(json.utf8))
            return nil
        } catch {
            return DecodingErrorMapper.appError(from: error)
        }
    }

    private func decodeEventCreate(_ json: String) -> AppError? {
        do {
            _ = try JSONCoding.decoder.decode(EventCreateInput.self, from: Data(json.utf8))
            return nil
        } catch {
            return DecodingErrorMapper.appError(from: error)
        }
    }

    // MARK: - keyNotFound

    func testKeyNotFoundProducesMissingFieldMessage() throws {
        let error = try XCTUnwrap(decodeReminderCreate(#"{"listId":"x"}"#))
        XCTAssertEqual(error.code, "JSON_INPUT_INVALID")
        XCTAssertEqual(error.message, "Missing required field: title")
        XCTAssertEqual(error.details, ["field": "title"])
        XCTAssertEqual(error.hint, "Fix the field 'title' in the input JSON.")
    }

    func testNestedKeyNotFoundUsesDottedPath() throws {
        // location.title is required inside StructuredLocationInput.
        let json = #"{"title":"a","listId":"x","location":{"latitude":1.0,"longitude":2.0}}"#
        let error = try XCTUnwrap(decodeReminderCreate(json))
        XCTAssertEqual(error.message, "Missing required field: location.title")
        XCTAssertEqual(error.details, ["field": "location.title"])
        XCTAssertEqual(error.hint, "Fix the field 'location.title' in the input JSON.")
    }

    // MARK: - typeMismatch

    func testTypeMismatchStringField() throws {
        let json = #"{"title":123,"listId":"x"}"#
        let error = try XCTUnwrap(decodeReminderCreate(json))
        XCTAssertEqual(error.message, "Field 'title' has wrong type (expected String)")
        XCTAssertEqual(error.details, ["field": "title"])
    }

    func testTypeMismatchNumberFieldNested() throws {
        let json = #"{"title":"a","listId":"x","location":{"title":"t","latitude":"nope","longitude":2.0}}"#
        let error = try XCTUnwrap(decodeReminderCreate(json))
        XCTAssertEqual(error.message, "Field 'location.latitude' has wrong type (expected Number)")
        XCTAssertEqual(error.details, ["field": "location.latitude"])
    }

    func testTypeMismatchArrayIndexPath() throws {
        let json = """
        {"title":"a","calendarId":"c","start":"2026-01-01T00:00:00+09:00",\
        "end":"2026-01-01T01:00:00+09:00","alarms":[{"offsetMinutes":"x"}]}
        """
        let error = try XCTUnwrap(decodeEventCreate(json))
        XCTAssertEqual(error.message, "Field 'alarms[0].offsetMinutes' has wrong type (expected Int)")
        XCTAssertEqual(error.details, ["field": "alarms[0].offsetMinutes"])
    }

    // MARK: - valueNotFound

    func testValueNotFoundProducesNotNullMessage() throws {
        let json = #"{"title":null,"listId":"x"}"#
        let error = try XCTUnwrap(decodeReminderCreate(json))
        XCTAssertEqual(error.message, "Field 'title' must not be null (expected String)")
        XCTAssertEqual(error.details, ["field": "title"])
        XCTAssertEqual(error.hint, "Fix the field 'title' in the input JSON.")
    }

    // MARK: - dataCorrupted (JSON syntax)

    func testDataCorruptedSyntaxError() throws {
        let error = try XCTUnwrap(decodeReminderCreate(#"{"title":}"#))
        XCTAssertEqual(error.code, "JSON_INPUT_INVALID")
        XCTAssertTrue(error.message.hasPrefix("Invalid JSON syntax"), error.message)
        // No specific field for a structural error.
        XCTAssertNil(error.details)
        XCTAssertEqual(error.hint, "Provide syntactically valid JSON.")
    }

    func testEmptyInputIsSyntaxError() throws {
        let error = try XCTUnwrap(decodeReminderCreate(""))
        XCTAssertEqual(error.code, "JSON_INPUT_INVALID")
        XCTAssertTrue(error.message.hasPrefix("Invalid JSON syntax"), error.message)
    }

    // MARK: - enum invalid value (synthesized RawRepresentable decoding)

    private enum Color: String, Decodable {
        case red, green, blue
    }

    private struct ColorBox: Decodable {
        let color: Color
    }

    private struct PriorityBox: Decodable {
        let priority: Priority
    }

    func testInvalidEnumValueExtractsFieldAndValue() throws {
        // A field not in the registry: no expected-values list, but field + value.
        let error: AppError
        do {
            _ = try JSONCoding.decoder.decode(ColorBox.self, from: Data(#"{"color":"purple"}"#.utf8))
            return XCTFail("expected decode failure")
        } catch let caught {
            error = DecodingErrorMapper.appError(from: caught)
        }
        XCTAssertEqual(error.code, "JSON_INPUT_INVALID")
        XCTAssertEqual(error.message, "Field 'color' has invalid value 'purple'")
        XCTAssertEqual(error.details, ["field": "color"])
    }

    func testInvalidEnumValueAppendsAllowedValuesForKnownField() throws {
        // `priority` is in the registry, so the allowed values are appended.
        let error: AppError
        do {
            _ = try JSONCoding.decoder.decode(PriorityBox.self, from: Data(#"{"priority":"urgent"}"#.utf8))
            return XCTFail("expected decode failure")
        } catch let caught {
            error = DecodingErrorMapper.appError(from: caught)
        }
        XCTAssertEqual(
            error.message,
            "Field 'priority' has invalid value 'urgent' (expected one of: none, low, medium, high)"
        )
        XCTAssertEqual(error.details, ["field": "priority"])
    }

    // MARK: - non-DecodingError fallback

    func testNonDecodingErrorFallsBackToGenericMessage() {
        struct Boom: Error {}
        let error = DecodingErrorMapper.appError(from: Boom())
        XCTAssertEqual(error.code, "JSON_INPUT_INVALID")
        XCTAssertTrue(error.message.hasPrefix("JSON decode error:"), error.message)
    }
}
