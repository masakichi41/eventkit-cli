import EventKitCore
import XCTest

final class TagHelperTests: XCTestCase {
    // MARK: - extract

    func testExtractFromNil() {
        XCTAssertEqual(TagHelper.extract(from: nil), [])
    }

    func testExtractFromEmpty() {
        XCTAssertEqual(TagHelper.extract(from: ""), [])
    }

    func testExtractNoTags() {
        XCTAssertEqual(TagHelper.extract(from: "hello world"), [])
    }

    func testExtractSingleTag() {
        XCTAssertEqual(TagHelper.extract(from: "hello #foo"), ["foo"])
    }

    func testExtractMultipleTags() {
        XCTAssertEqual(TagHelper.extract(from: "buy milk\n\n#shopping #home"), ["shopping", "home"])
    }

    func testExtractDeduplicatesPreservingOrder() {
        XCTAssertEqual(TagHelper.extract(from: "#foo #bar #foo #baz"), ["foo", "bar", "baz"])
    }

    func testExtractJapaneseTag() {
        XCTAssertEqual(TagHelper.extract(from: "買い物 #食料品 #日用品"), ["食料品", "日用品"])
    }

    func testExtractIgnoresDoubleHash() {
        XCTAssertEqual(TagHelper.extract(from: "##foo"), ["foo"])
    }

    func testExtractHandlesInlineTags() {
        XCTAssertEqual(TagHelper.extract(from: "meet #alice at #cafe"), ["alice", "cafe"])
    }

    // MARK: - strip

    func testStripNil() {
        XCTAssertNil(TagHelper.strip(from: nil))
    }

    func testStripEmpty() {
        XCTAssertNil(TagHelper.strip(from: ""))
    }

    func testStripNoTagsReturnsSame() {
        XCTAssertEqual(TagHelper.strip(from: "hello world"), "hello world")
    }

    func testStripRemovesTagSuffix() {
        XCTAssertEqual(TagHelper.strip(from: "buy milk\n\n#shopping #home"), "buy milk")
    }

    func testStripReturnsNilWhenOnlyTags() {
        XCTAssertNil(TagHelper.strip(from: "#foo #bar"))
    }

    func testStripRemovesInlineTags() {
        XCTAssertEqual(TagHelper.strip(from: "meet #alice at cafe"), "meet  at cafe")
    }

    // MARK: - inject

    func testInjectNilTagsReturnsNotesUnchanged() {
        XCTAssertEqual(TagHelper.inject(tags: nil, into: "hello"), "hello")
        XCTAssertNil(TagHelper.inject(tags: nil, into: nil))
        XCTAssertEqual(TagHelper.inject(tags: nil, into: "hello #foo"), "hello #foo")
    }

    func testInjectEmptyTagsStripsExistingTags() {
        XCTAssertEqual(TagHelper.inject(tags: [], into: "hello #foo"), "hello")
        XCTAssertNil(TagHelper.inject(tags: [], into: "#foo #bar"))
        XCTAssertNil(TagHelper.inject(tags: [], into: nil))
    }

    func testInjectAppendsToExistingNotes() {
        XCTAssertEqual(
            TagHelper.inject(tags: ["shopping", "home"], into: "buy milk"),
            "buy milk\n\n#shopping #home"
        )
    }

    func testInjectReplacesExistingTags() {
        XCTAssertEqual(
            TagHelper.inject(tags: ["work"], into: "hello\n\n#foo #bar"),
            "hello\n\n#work"
        )
    }

    func testInjectIntoNilNotes() {
        XCTAssertEqual(TagHelper.inject(tags: ["foo"], into: nil), "#foo")
    }

    func testInjectStripsLeadingHashFromInputTag() {
        XCTAssertEqual(TagHelper.inject(tags: ["#foo"], into: nil), "#foo")
    }

    func testInjectDropsInvalidTags() {
        XCTAssertEqual(TagHelper.inject(tags: ["foo bar", "baz"], into: nil), "#baz")
        XCTAssertEqual(TagHelper.inject(tags: ["", "foo"], into: nil), "#foo")
    }

    func testInjectDeduplicatesInputTags() {
        XCTAssertEqual(TagHelper.inject(tags: ["foo", "foo"], into: nil), "#foo")
    }

    // MARK: - round-trip

    func testRoundTripExtractAfterInject() {
        let injected = TagHelper.inject(tags: ["shopping", "home"], into: "buy milk")
        XCTAssertEqual(TagHelper.extract(from: injected), ["shopping", "home"])
        XCTAssertEqual(TagHelper.strip(from: injected), "buy milk")
    }

    func testRoundTripPreservesJapanese() {
        let injected = TagHelper.inject(tags: ["食料品"], into: "牛乳を買う")
        XCTAssertEqual(TagHelper.extract(from: injected), ["食料品"])
        XCTAssertEqual(TagHelper.strip(from: injected), "牛乳を買う")
    }
}
