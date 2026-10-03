import EventKitCore
import XCTest

final class TitleMatcherTests: XCTestCase {
    private let candidates = [
        TitleMatcher.Candidate(id: "A", title: "買い物"),
        TitleMatcher.Candidate(id: "B", title: "Inbox"),
        TitleMatcher.Candidate(id: "C", title: "Work"),
        TitleMatcher.Candidate(id: "D", title: "work"),
    ]

    func testMatchOneIsCaseInsensitiveAndTrims() throws {
        let match = try TitleMatcher.matchOne(
            title: "  inbox ",
            among: candidates,
            entityLabel: "Reminder list",
            idFieldName: "listId"
        )
        XCTAssertEqual(match.id, "B")
    }

    func testMatchOneNotFoundCarriesAllCandidates() {
        XCTAssertThrowsError(
            try TitleMatcher.matchOne(
                title: "存在しない",
                among: candidates,
                entityLabel: "Reminder list",
                idFieldName: "listId"
            )
        ) { error in
            guard case let AppError.notFound(message, details, hint) = error else {
                return XCTFail("Expected notFound, got \(error)")
            }
            XCTAssertTrue(message.contains("存在しない"))
            XCTAssertEqual(details?.values["candidateIds"], .stringArray(["A", "B", "C", "D"]))
            XCTAssertEqual(details?.values["candidateTitles"], .stringArray(["買い物", "Inbox", "Work", "work"]))
            XCTAssertNotNil(hint)
        }
    }

    func testMatchOneAmbiguousCarriesMatchingCandidatesOnly() {
        XCTAssertThrowsError(
            try TitleMatcher.matchOne(
                title: "WORK",
                among: candidates,
                entityLabel: "Reminder list",
                idFieldName: "listId"
            )
        ) { error in
            guard case let AppError.invalidArgument(message, details, hint) = error else {
                return XCTFail("Expected invalidArgument, got \(error)")
            }
            XCTAssertTrue(message.contains("WORK"))
            XCTAssertEqual(details?.values["candidateIds"], .stringArray(["C", "D"]))
            XCTAssertEqual(hint?.contains("listId"), true)
        }
    }

    func testMatchAllReturnsEverySameTitledCandidate() throws {
        let matches = try TitleMatcher.matchAll(
            title: "work",
            among: candidates,
            entityLabel: "Calendar"
        )
        XCTAssertEqual(matches.map(\.id), ["C", "D"])
    }

    func testMatchAllNotFoundThrows() {
        XCTAssertThrowsError(
            try TitleMatcher.matchAll(title: "nope", among: candidates, entityLabel: "Calendar")
        ) { error in
            guard case AppError.notFound = error else {
                return XCTFail("Expected notFound, got \(error)")
            }
        }
    }

    func testUnicodeCaseFolding() throws {
        let cafe = [TitleMatcher.Candidate(id: "X", title: "Café")]
        let match = try TitleMatcher.matchOne(
            title: "café",
            among: cafe,
            entityLabel: "Calendar",
            idFieldName: "calendarId"
        )
        XCTAssertEqual(match.id, "X")
    }

    // MARK: - matchIds (--calendar-id / --list-id filters)

    func testMatchIdsReturnsKnownIdsDeduplicated() throws {
        let matches = try TitleMatcher.matchIds(
            ["C", "A", "C"],
            among: candidates,
            entityLabel: "Reminder list",
            optionName: "--list-id"
        )
        XCTAssertEqual(matches.map(\.id), ["C", "A"])
    }

    func testMatchIdsAllUnknownIsNotFoundInsteadOfNoFilter() {
        XCTAssertThrowsError(
            try TitleMatcher.matchIds(["BOGUS"], among: candidates, entityLabel: "Reminder list", optionName: "--list-id")
        ) { error in
            guard case let AppError.notFound(message, details, hint) = error else {
                return XCTFail("Expected notFound, got \(error)")
            }
            XCTAssertEqual(message, "Reminder list not found for --list-id: BOGUS")
            XCTAssertEqual(details?.values["missingIds"], .stringArray(["BOGUS"]))
            XCTAssertEqual(details?.values["candidateIds"], .stringArray(["A", "B", "C", "D"]))
            XCTAssertNotNil(hint)
        }
    }

    func testMatchIdsPartiallyUnknownReportsOnlyMissing() {
        XCTAssertThrowsError(
            try TitleMatcher.matchIds(["A", "X", "Y"], among: candidates, entityLabel: "Calendar", optionName: "--calendar-id")
        ) { error in
            XCTAssertEqual((error as? AppError)?.code, "NOT_FOUND")
            XCTAssertEqual((error as? AppError)?.details?.values["missingIds"], .stringArray(["X", "Y"]))
        }
    }
}
