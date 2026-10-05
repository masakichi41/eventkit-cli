import EventKitCore
import XCTest

final class DedupeKeyTests: XCTestCase {
    func testValidateTrimsSurroundingWhitespace() throws {
        XCTAssertEqual(try DedupeKey.validate("  src:portal-12345 \n"), "src:portal-12345")
    }

    func testValidateRejectsEmptyWhitespaceAndHash() {
        for raw in ["", "   ", "src: portal", "src:a#b"] {
            XCTAssertThrowsError(try DedupeKey.validate(raw), raw) { error in
                XCTAssertEqual((error as? AppError)?.code, "INVALID_ARGUMENT")
            }
        }
    }

    func testNotesContainKeyMatchesWholeTokenOnly() {
        let notes = "Submit via portal\n\nsrc:portal-12 #school"
        XCTAssertTrue(DedupeKey.notes(notes, contain: "src:portal-12"))
        XCTAssertFalse(DedupeKey.notes(notes, contain: "src:portal-1"))
        XCTAssertFalse(DedupeKey.notes("src:portal-123", contain: "src:portal-12"))
        XCTAssertFalse(DedupeKey.notes(nil, contain: "src:portal-12"))
    }

    func testNotesContainKeyIsCaseSensitive() {
        XCTAssertFalse(DedupeKey.notes("SRC:Portal-12", contain: "src:portal-12"))
    }

    func testAppendingAddsKeyAsOwnParagraph() {
        XCTAssertEqual(DedupeKey.appending("src:a-1", to: nil), "src:a-1")
        XCTAssertEqual(DedupeKey.appending("src:a-1", to: "  "), "src:a-1")
        XCTAssertEqual(DedupeKey.appending("src:a-1", to: "Read chapter 3\n"), "Read chapter 3\n\nsrc:a-1")
    }

    func testAppendingKeepsNotesThatAlreadyHaveKey() {
        XCTAssertEqual(DedupeKey.appending("src:a-1", to: "src:a-1 memo"), "src:a-1 memo")
    }

    func testAppendedKeySurvivesTagInjection() {
        let notes = TagHelper.inject(tags: ["school"], into: DedupeKey.appending("src:a-1", to: "memo"))
        XCTAssertEqual(notes, "memo\n\nsrc:a-1\n\n#school")
        XCTAssertTrue(DedupeKey.notes(notes, contain: "src:a-1"))
        XCTAssertEqual(TagHelper.extract(from: notes), ["school"])
    }
}
