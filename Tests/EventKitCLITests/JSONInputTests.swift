import EventKitCLI
import XCTest

final class JSONInputTests: XCTestCase {
    func testInputJsonWorks() throws {
        let options = try JSONInputOptions.parse(["--input-json", #"{"title":"hello"}"#])
        let data = try options.readJSON()
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"title":"hello"}"#)
    }

    func testMultipleSourcesThrow() throws {
        // ArgumentParser won't let --input-stdin and --input-json coexist in parse,
        // so test the readJSON guard directly via file + stdin combination
        let options = try JSONInputOptions.parse(["--input-json", "{}", "--input-stdin"])
        XCTAssertThrowsError(try options.readJSON())
    }

    func testMissingSourceThrows() throws {
        let options = try JSONInputOptions.parse([])
        XCTAssertThrowsError(try options.readJSON())
    }

    func testInputFileWorks() throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
        let fileURL = directory.appendingPathComponent(UUID().uuidString).appendingPathExtension("json")
        try Data(#"{"title":"file"}"#.utf8).write(to: fileURL)

        let options = try JSONInputOptions.parse(["--input-file", fileURL.path])
        let data = try options.readJSON()
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"title":"file"}"#)
    }
}
