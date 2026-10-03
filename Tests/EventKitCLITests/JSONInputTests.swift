import EventKitCLI
import EventKitCore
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

    func testUnreadableInputFileIsIOFailed() throws {
        let missing = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("json")
        let options = try JSONInputOptions.parse(["--input-file", missing.path])
        XCTAssertThrowsError(try options.readJSON()) { error in
            let appError = error as? AppError
            XCTAssertEqual(appError?.code, "IO_FAILED")
            XCTAssertEqual(appError?.exitCode, 5)
            XCTAssertEqual(appError?.details, ["path": missing.path])
        }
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
