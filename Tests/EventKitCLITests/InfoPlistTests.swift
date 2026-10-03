import Foundation
import XCTest

/// The plist embedded into the executable via `-sectcreate __TEXT __info_plist`
/// (see Package.swift). `CFBundleIdentifier` gives codesign a stable
/// Identifier, which TCC uses to recognise the binary across rebuilds.
final class InfoPlistTests: XCTestCase {
    func testEmbeddedInfoPlistHasBundleIdentity() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("../../Sources/eventkit/Info.plist")
            .standardizedFileURL
        let data = try Data(contentsOf: url)
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
        XCTAssertEqual(plist["CFBundleIdentifier"] as? String, "io.github.masakichi41.eventkit")
        XCTAssertEqual(plist["CFBundleName"] as? String, "eventkit")
        XCTAssertNotNil(plist["NSCalendarsFullAccessUsageDescription"])
        XCTAssertNotNil(plist["NSRemindersFullAccessUsageDescription"])
    }
}
