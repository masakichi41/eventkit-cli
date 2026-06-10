import EventKitCore
import XCTest

final class EnvelopeTests: XCTestCase {
    private struct SampleItem: Codable {
        let id: String
    }

    func testSuccessEnvelopeEncoding() throws {
        let data = try JSONCoding.encoder.encode(SuccessEnvelope(item: SampleItem(id: "1")))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"item":{"id":"1"},"ok":true}"#)
    }

    func testSuccessEnvelopeOmitsWarningAndSkippedWhenNil() throws {
        // No-duplicate path must produce the exact same bytes as the original
        // success shape (no `warning`, no `skipped` keys).
        let data = try JSONCoding.encoder.encode(
            SuccessEnvelope(item: SampleItem(id: "1"), warning: nil, skipped: nil)
        )
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"item":{"id":"1"},"ok":true}"#)
    }

    func testSuccessEnvelopeIncludesWarningWithoutSkipped() throws {
        // warn policy: item is the newly created one, warning attached, no skipped.
        let warning = Warning(
            code: "DUPLICATE_SUSPECTED",
            duplicateOf: "EXISTING_ID",
            message: "A reminder with the same title and due date already exists in this list."
        )
        let data = try JSONCoding.encoder.encode(
            SuccessEnvelope(item: SampleItem(id: "new"), warning: warning, skipped: nil)
        )
        XCTAssertEqual(
            String(decoding: data, as: UTF8.self),
            #"{"item":{"id":"new"},"ok":true,"warning":{"code":"DUPLICATE_SUSPECTED","duplicateOf":"EXISTING_ID","message":"A reminder with the same title and due date already exists in this list."}}"#
        )
    }

    func testSuccessEnvelopeIncludesWarningAndSkipped() throws {
        // skip policy: item is the existing one, skipped:true and warning present.
        let warning = Warning(
            code: "DUPLICATE_SUSPECTED",
            duplicateOf: "EXISTING_ID",
            message: "An event with the same title and start/end already exists in this calendar."
        )
        let data = try JSONCoding.encoder.encode(
            SuccessEnvelope(item: SampleItem(id: "EXISTING_ID"), warning: warning, skipped: true)
        )
        XCTAssertEqual(
            String(decoding: data, as: UTF8.self),
            #"{"item":{"id":"EXISTING_ID"},"ok":true,"skipped":true,"warning":{"code":"DUPLICATE_SUSPECTED","duplicateOf":"EXISTING_ID","message":"An event with the same title and start/end already exists in this calendar."}}"#
        )
    }

    func testWarningEncodesAllFields() throws {
        let warning = Warning(code: "DUPLICATE_SUSPECTED", duplicateOf: "X", message: "m")
        let data = try JSONCoding.encoder.encode(warning)
        XCTAssertEqual(
            String(decoding: data, as: UTF8.self),
            #"{"code":"DUPLICATE_SUSPECTED","duplicateOf":"X","message":"m"}"#
        )
    }

    func testListEnvelopeEncodingWithHasMore() throws {
        let data = try JSONCoding.encoder.encode(ListEnvelope(items: [SampleItem(id: "1")], count: 2, hasMore: true))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"count":2,"hasMore":true,"items":[{"id":"1"}],"ok":true}"#)
    }

    func testListEnvelopeOmitsHasMoreWhenNil() throws {
        let data = try JSONCoding.encoder.encode(ListEnvelope(items: [SampleItem(id: "1")], count: 1, hasMore: nil))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"count":1,"items":[{"id":"1"}],"ok":true}"#)
    }

    func testListEnvelopeOmitsResolvedRangeWhenNil() throws {
        let data = try JSONCoding.encoder.encode(ListEnvelope(items: [SampleItem(id: "1")], count: 1, hasMore: false))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"count":1,"hasMore":false,"items":[{"id":"1"}],"ok":true}"#)
    }

    func testListEnvelopeIncludesResolvedRange() throws {
        let range = ResolvedRange(start: "2026-06-10T00:00:00+09:00", end: "2026-06-11T00:00:00+09:00")
        let data = try JSONCoding.encoder.encode(
            ListEnvelope(items: [SampleItem(id: "1")], count: 1, hasMore: false, resolvedRange: range)
        )
        XCTAssertEqual(
            String(decoding: data, as: UTF8.self),
            #"{"count":1,"hasMore":false,"items":[{"id":"1"}],"ok":true,"resolvedRange":{"end":"2026-06-11T00:00:00+09:00","start":"2026-06-10T00:00:00+09:00"}}"#
        )
    }

    func testResolvedRangeOmitsAbsentSide() throws {
        // reminder list with only --due-start -> end omitted.
        let range = ResolvedRange(start: "2026-06-10T00:00:00+09:00", end: nil)
        let data = try JSONCoding.encoder.encode(range)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"start":"2026-06-10T00:00:00+09:00"}"#)
    }

    func testDeleteEnvelopeEncoding() throws {
        let data = try JSONCoding.encoder.encode(DeleteEnvelope<NoDeletedItem>(deletedId: "abc"))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"deletedId":"abc","ok":true}"#)
    }

    func testDeleteEnvelopeOmitsDeletedItemWhenNil() throws {
        // Backward compatibility: a nil snapshot must not emit a `deletedItem` key.
        let data = try JSONCoding.encoder.encode(DeleteEnvelope<SampleItem>(deletedId: "abc", deletedItem: nil))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"deletedId":"abc","ok":true}"#)
    }

    func testDeleteEnvelopeEncodingWithDeletedItem() throws {
        let envelope = DeleteEnvelope(deletedId: "abc", deletedItem: SampleItem(id: "1"))
        let data = try JSONCoding.encoder.encode(envelope)
        XCTAssertEqual(
            String(decoding: data, as: UTF8.self),
            #"{"deletedId":"abc","deletedItem":{"id":"1"},"ok":true}"#
        )
    }

    func testErrorEnvelopeEncoding() throws {
        let envelope = ErrorEnvelope(error: .init(code: "NOT_FOUND", message: "missing"))
        let data = try JSONCoding.encoder.encode(envelope)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"error":{"code":"NOT_FOUND","message":"missing"},"ok":false}"#)
    }

    func testErrorEnvelopeOmitsHintWhenNil() throws {
        let envelope = ErrorEnvelope(error: .init(code: "INVALID_ARGUMENT", message: "bad"))
        let data = try JSONCoding.encoder.encode(envelope)
        XCTAssertEqual(
            String(decoding: data, as: UTF8.self),
            #"{"error":{"code":"INVALID_ARGUMENT","message":"bad"},"ok":false}"#
        )
    }

    func testErrorEnvelopeIncludesHintWhenPresent() throws {
        let envelope = ErrorEnvelope(error: .init(code: "NOT_FOUND", message: "missing", hint: "retry list"))
        let data = try JSONCoding.encoder.encode(envelope)
        XCTAssertEqual(
            String(decoding: data, as: UTF8.self),
            #"{"error":{"code":"NOT_FOUND","hint":"retry list","message":"missing"},"ok":false}"#
        )
    }

    func testErrorEnvelopeIncludesHintAndDetails() throws {
        let envelope = ErrorEnvelope(
            error: .init(
                code: "JSON_INPUT_INVALID",
                message: "Missing required field: title",
                hint: "Fix the field 'title' in the input JSON.",
                details: ["field": "title"]
            )
        )
        let data = try JSONCoding.encoder.encode(envelope)
        XCTAssertEqual(
            String(decoding: data, as: UTF8.self),
            #"{"error":{"code":"JSON_INPUT_INVALID","details":{"field":"title"},"hint":"Fix the field 'title' in the input JSON.","message":"Missing required field: title"},"ok":false}"#
        )
    }

    func testErrorEnvelopeEncodesStringDetailsLikeBefore() throws {
        let envelope = ErrorEnvelope(
            error: .init(code: "JSON_INPUT_INVALID", message: "bad", details: ["path": "/tmp/x.json"])
        )
        let data = try JSONCoding.encoder.encode(envelope)
        XCTAssertEqual(
            String(decoding: data, as: UTF8.self),
            #"{"error":{"code":"JSON_INPUT_INVALID","details":{"path":"/tmp/x.json"},"message":"bad"},"ok":false}"#
        )
    }

    func testErrorEnvelopeEncodesMissingIdsAsArray() throws {
        let envelope = ErrorEnvelope(
            error: .init(
                code: "NOT_FOUND",
                message: "One or more reminders were not found",
                details: ErrorDetails(["missingIds": .stringArray(["A", "B"])])
            )
        )
        let data = try JSONCoding.encoder.encode(envelope)
        XCTAssertEqual(
            String(decoding: data, as: UTF8.self),
            #"{"error":{"code":"NOT_FOUND","details":{"missingIds":["A","B"]},"message":"One or more reminders were not found"},"ok":false}"#
        )
    }

    func testMultiItemSuccessUsesItemsCountShape() throws {
        // The batch complete/uncomplete response reuses ListEnvelope with no
        // hasMore, yielding {"count":N,"items":[...],"ok":true}.
        let data = try JSONCoding.encoder.encode(
            ListEnvelope(items: [SampleItem(id: "1"), SampleItem(id: "2")], count: 2, hasMore: nil)
        )
        XCTAssertEqual(
            String(decoding: data, as: UTF8.self),
            #"{"count":2,"items":[{"id":"1"},{"id":"2"}],"ok":true}"#
        )
    }
}
