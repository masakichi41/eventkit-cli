import EventKit
import EventKitCore
import XCTest

final class ReminderBatchTests: XCTestCase {
    private struct StubProvider: EventStoreProviding {
        let store: EKEventStore
        func requestReminderAccess() async throws {}
        func requestCalendarAccess() async throws {}
    }

    // MARK: - Dedup helper

    func testDeduplicatePreservesOrderAndFirstOccurrence() {
        XCTAssertEqual(["A", "B", "A", "C", "B"].deduplicatedPreservingOrder(), ["A", "B", "C"])
        XCTAssertEqual(["A"].deduplicatedPreservingOrder(), ["A"])
        XCTAssertEqual([String]().deduplicatedPreservingOrder(), [])
    }

    // MARK: - Atomic resolution

    func testCompleteWithEmptyIdsThrowsInvalidArgument() {
        let service = ReminderService(provider: StubProvider(store: EKEventStore()))
        XCTAssertThrowsError(try service.complete(ids: [])) { error in
            guard case .invalidArgument? = (error as? AppError) else {
                return XCTFail("Expected invalidArgument, got \(error)")
            }
        }
    }

    func testCompleteAbortsWhenAllIdsMissingAndReportsMissingIds() {
        let service = ReminderService(provider: StubProvider(store: EKEventStore()))
        let ids = ["missing-1", "missing-2", "missing-3"]

        XCTAssertThrowsError(try service.complete(ids: ids)) { error in
            assertNotFound(error, missingIds: ids)
        }
    }

    func testUncompleteAbortsWhenAllIdsMissingAndReportsMissingIds() {
        let service = ReminderService(provider: StubProvider(store: EKEventStore()))
        let ids = ["missing-1", "missing-2"]

        XCTAssertThrowsError(try service.uncomplete(ids: ids)) { error in
            assertNotFound(error, missingIds: ids)
        }
    }

    func testCompleteDedupesMissingIdsInReport() {
        let service = ReminderService(provider: StubProvider(store: EKEventStore()))

        XCTAssertThrowsError(try service.complete(ids: ["x", "x", "y"])) { error in
            assertNotFound(error, missingIds: ["x", "y"])
        }
    }

    private func assertNotFound(
        _ error: Error,
        missingIds expected: [String],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard case let .notFound(_, details, _)? = (error as? AppError) else {
            return XCTFail("Expected notFound, got \(error)", file: file, line: line)
        }
        XCTAssertEqual(
            details?.values["missingIds"],
            .stringArray(expected),
            file: file,
            line: line
        )
    }
}
