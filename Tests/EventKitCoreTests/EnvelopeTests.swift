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

    func testListEnvelopeEncodingWithHasMore() throws {
        let data = try JSONCoding.encoder.encode(ListEnvelope(items: [SampleItem(id: "1")], count: 2, hasMore: true))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"count":2,"hasMore":true,"items":[{"id":"1"}],"ok":true}"#)
    }

    func testListEnvelopeOmitsHasMoreWhenNil() throws {
        let data = try JSONCoding.encoder.encode(ListEnvelope(items: [SampleItem(id: "1")], count: 1, hasMore: nil))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"count":1,"items":[{"id":"1"}],"ok":true}"#)
    }

    func testDeleteEnvelopeEncoding() throws {
        let data = try JSONCoding.encoder.encode(DeleteEnvelope(deletedId: "abc"))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"deletedId":"abc","ok":true}"#)
    }

    func testErrorEnvelopeEncoding() throws {
        let envelope = ErrorEnvelope(error: .init(code: "NOT_FOUND", message: "missing"))
        let data = try JSONCoding.encoder.encode(envelope)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"error":{"code":"NOT_FOUND","message":"missing"},"ok":false}"#)
    }
}
