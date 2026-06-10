import EventKit
import EventKitCore
import XCTest

final class ReminderCreateBatchTests: XCTestCase {
    private struct StubProvider: EventStoreProviding {
        let store: EKEventStore
        func requestReminderAccess() async throws {}
        func requestCalendarAccess() async throws {}
    }

    // MARK: - Decode branching (single vs items)

    private func decodeRequest(_ json: String) throws -> ReminderCreateRequest {
        try JSONCoding.decoder.decode(ReminderCreateRequest.self, from: Data(json.utf8))
    }

    func testSingleObjectDecodesToSingleCase() throws {
        let request = try decodeRequest(#"{"title":"Buy milk","listId":"L1"}"#)
        guard case let .single(input) = request else {
            return XCTFail("Expected .single, got \(request)")
        }
        XCTAssertEqual(input.title, "Buy milk")
        XCTAssertEqual(input.listId, "L1")
    }

    func testItemsWrapperDecodesToBatchCasePreservingOrder() throws {
        let json = #"{"items":[{"title":"Eggs","listId":"L1"},{"title":"Milk","listId":"L2"},{"title":"Bread","listId":"L1"}]}"#
        let request = try decodeRequest(json)
        guard case let .batch(inputs) = request else {
            return XCTFail("Expected .batch, got \(request)")
        }
        XCTAssertEqual(inputs.map(\.title), ["Eggs", "Milk", "Bread"])
        XCTAssertEqual(inputs.map(\.listId), ["L1", "L2", "L1"])
    }

    func testEmptyItemsArrayDecodesToEmptyBatch() throws {
        // An empty array is valid JSON and decodes fine; the count guard lives in
        // the service so this stays a decode success.
        let request = try decodeRequest(#"{"items":[]}"#)
        guard case let .batch(inputs) = request else {
            return XCTFail("Expected .batch, got \(request)")
        }
        XCTAssertTrue(inputs.isEmpty)
    }

    // MARK: - Decode error positioning

    private func decodeError(_ json: String) -> AppError? {
        do {
            _ = try decodeRequest(json)
            return nil
        } catch {
            return DecodingErrorMapper.appError(from: error)
        }
    }

    func testSingleMissingFieldKeepsBareFieldName() throws {
        // Backward compatibility: the single form must report bare field names,
        // identical to the pre-batch contract (no `items[N]` prefix).
        let error = try XCTUnwrap(decodeError(#"{"listId":"L1"}"#))
        XCTAssertEqual(error.code, "JSON_INPUT_INVALID")
        XCTAssertEqual(error.message, "Missing required field: title")
        XCTAssertEqual(error.details, ["field": "title"])
    }

    func testBatchItemMissingFieldUsesIndexedPath() throws {
        // items[2] is missing the required `title`.
        let json = #"{"items":[{"title":"a","listId":"L1"},{"title":"b","listId":"L2"},{"listId":"L3"}]}"#
        let error = try XCTUnwrap(decodeError(json))
        XCTAssertEqual(error.code, "JSON_INPUT_INVALID")
        XCTAssertEqual(error.message, "Missing required field: items[2].title")
        XCTAssertEqual(error.details, ["field": "items[2].title"])
    }

    func testBatchItemTypeMismatchUsesIndexedPath() throws {
        let json = #"{"items":[{"title":"a","listId":"L1"},{"title":123,"listId":"L2"}]}"#
        let error = try XCTUnwrap(decodeError(json))
        XCTAssertEqual(error.message, "Field 'items[1].title' has wrong type (expected String)")
        XCTAssertEqual(error.details, ["field": "items[1].title"])
    }

    func testBatchNestedItemFieldUsesIndexedPath() throws {
        let json = #"{"items":[{"title":"a","listId":"L1","location":{"latitude":1.0,"longitude":2.0}}]}"#
        let error = try XCTUnwrap(decodeError(json))
        XCTAssertEqual(error.message, "Missing required field: items[0].location.title")
        XCTAssertEqual(error.details, ["field": "items[0].location.title"])
    }

    // MARK: - Count guards (service)

    func testEmptyItemsThrowsInvalidArgument() {
        let service = ReminderService(provider: StubProvider(store: EKEventStore()))
        XCTAssertThrowsError(try service.create(inputs: [])) { error in
            guard case let .invalidArgument(message, _, _)? = (error as? AppError) else {
                return XCTFail("Expected invalidArgument, got \(error)")
            }
            XCTAssertTrue(message.contains("at least 1"), "message: \(message)")
        }
    }

    func testOverLimitThrowsInvalidArgumentNamingTheLimit() {
        let service = ReminderService(provider: StubProvider(store: EKEventStore()))
        let inputs = (0..<51).map { makeInput(title: "t\($0)") }
        XCTAssertThrowsError(try service.create(inputs: inputs)) { error in
            guard case let .invalidArgument(message, _, _)? = (error as? AppError) else {
                return XCTFail("Expected invalidArgument, got \(error)")
            }
            XCTAssertTrue(
                message.contains("\(ReminderService.maxBatchCreateItems)"),
                "Expected the limit (\(ReminderService.maxBatchCreateItems)) in the message: \(message)"
            )
        }
    }

    func testExactlyMaxItemsPassesCountGuard() {
        // 50 items must clear the count guard; with an empty store they then fail
        // at listId resolution (item 0), proving the guard itself did not reject.
        let service = ReminderService(provider: StubProvider(store: EKEventStore()))
        let inputs = (0..<ReminderService.maxBatchCreateItems).map { makeInput(title: "t\($0)") }
        XCTAssertThrowsError(try service.create(inputs: inputs)) { error in
            guard case let .invalidArgument(message, _, _)? = (error as? AppError) else {
                return XCTFail("Expected invalidArgument from listId resolution, got \(error)")
            }
            // Not the count-limit message: it is an item validation failure.
            XCTAssertTrue(message.hasPrefix("items[0]:"), "message: \(message)")
        }
    }

    // MARK: - Atomic validation / itemIndex

    func testValidationFailureAbortsBatchWithItemIndex() {
        // With an empty store every listId is unresolvable, so the first item
        // fails and aborts the whole batch before any save. The error carries the
        // 0-based index and an `items[N]:`-prefixed message.
        let service = ReminderService(provider: StubProvider(store: EKEventStore()))
        let inputs = [makeInput(title: "a"), makeInput(title: "b")]
        XCTAssertThrowsError(try service.create(inputs: inputs)) { error in
            guard case let .invalidArgument(message, details, _)? = (error as? AppError) else {
                return XCTFail("Expected invalidArgument, got \(error)")
            }
            XCTAssertTrue(message.hasPrefix("items[0]:"), "message: \(message)")
            XCTAssertEqual(details?.values["itemIndex"], .string("0"))
        }
    }

    func testBatchItemFailureIsRemappedToInvalidArgument() {
        // The underlying listId failure is NOT_FOUND, but for a batch item the
        // request as a whole is invalid, so it surfaces as INVALID_ARGUMENT
        // (never NOT_FOUND) with the itemIndex attached.
        let service = ReminderService(provider: StubProvider(store: EKEventStore()))
        let inputs = [makeInput(title: "a")]
        XCTAssertThrowsError(try service.create(inputs: inputs)) { error in
            guard let appError = error as? AppError else {
                return XCTFail("Expected AppError, got \(error)")
            }
            XCTAssertEqual(appError.code, "INVALID_ARGUMENT")
            XCTAssertEqual(appError.details?.values["itemIndex"], .string("0"))
        }
    }

    // MARK: - Helpers

    private func makeInput(
        title: String,
        listId: String = "missing-list",
        url: String? = nil
    ) -> ReminderCreateInput {
        let json: [String: Any] = {
            var dict: [String: Any] = ["title": title, "listId": listId]
            if let url { dict["url"] = url }
            return dict
        }()
        let data = try! JSONSerialization.data(withJSONObject: json)
        return try! JSONCoding.decoder.decode(ReminderCreateInput.self, from: data)
    }
}
