import EventKit
import XCTest

@testable import EventKitCore

final class PermissionErrorsTests: XCTestCase {
    // MARK: - authorization status mapping

    func testFailureStatusMapping() {
        XCTAssertNil(AuthorizationService.failureStatus(for: .notDetermined))
        XCTAssertNil(AuthorizationService.failureStatus(for: .fullAccess))
        XCTAssertEqual(AuthorizationService.failureStatus(for: .denied), .denied)
        XCTAssertEqual(AuthorizationService.failureStatus(for: .restricted), .restricted)
        // Used to fall into the default branch and be reported as denied.
        XCTAssertEqual(AuthorizationService.failureStatus(for: .writeOnly), .writeOnly)
    }

    // MARK: - error shape

    func testEveryStatusIsPermissionDeniedWithStatusDetail() {
        let statuses: [PermissionErrors.Status] = [.denied, .restricted, .writeOnly, .notGranted, .sandboxBlocked]
        for status in statuses {
            let error = PermissionErrors.error(status, entity: .reminders)
            XCTAssertEqual(error.code, "PERMISSION_DENIED")
            XCTAssertEqual(error.exitCode, 3)
            XCTAssertEqual(error.details, ["status": status.rawValue])
            XCTAssertNotNil(error.hint)
        }
    }

    func testDeniedHintPointsAtLaunchingApp() throws {
        let error = PermissionErrors.error(.denied, entity: .calendars)
        let hint = try XCTUnwrap(error.hint)
        XCTAssertTrue(hint.contains("Privacy & Security > Calendars"), hint)
        XCTAssertTrue(hint.contains("Terminal"), hint)
        XCTAssertTrue(hint.contains("not to eventkit itself"), hint)
    }

    func testNotGrantedHintExplainsDialog() throws {
        let hint = try XCTUnwrap(PermissionErrors.error(.notGranted, entity: .reminders).hint)
        XCTAssertTrue(hint.contains("dialog"), hint)
        XCTAssertTrue(hint.contains("Privacy & Security > Reminders"), hint)
    }

    func testSandboxHintNamesClaudeCodeSettings() throws {
        let hint = try XCTUnwrap(PermissionErrors.sandboxBlocked().hint)
        XCTAssertTrue(hint.contains("sandbox.network.allowMachLookup"), hint)
        XCTAssertTrue(hint.contains("com.apple.CalendarAgent"), hint)
        XCTAssertTrue(hint.contains("com.apple.remindd"), hint)
        XCTAssertTrue(hint.contains("sandbox.excludedCommands"), hint)
        XCTAssertTrue(hint.contains("eventkit *"), hint)
    }

    // MARK: - sandbox detection

    func testDetectsXPCConnectionInvalidCode() {
        let error = NSError(domain: NSCocoaErrorDomain, code: 4099)
        XCTAssertTrue(PermissionErrors.isSandboxBlocked(error))
    }

    func testDetectsMachLookupFailureInDescription() {
        let error = NSError(domain: "EKErrorDomain", code: 1, userInfo: [
            NSDebugDescriptionErrorKey: "The connection to service named com.apple.remindd was invalidated: failed at lookup with error 159 - Sandbox restriction.",
        ])
        XCTAssertTrue(PermissionErrors.isSandboxBlocked(error))

        let mach = NSError(domain: "x", code: 0, userInfo: [NSLocalizedDescriptionKey: "Mach error 4099 - unknown"])
        XCTAssertTrue(PermissionErrors.isSandboxBlocked(mach))
    }

    func testDetectsUnderlyingSandboxError() {
        let underlying = NSError(domain: NSCocoaErrorDomain, code: 4099)
        let error = NSError(domain: "EKErrorDomain", code: 29, userInfo: [NSUnderlyingErrorKey: underlying])
        XCTAssertTrue(PermissionErrors.isSandboxBlocked(error))
    }

    func testOtherErrorsAreNotSandbox() {
        XCTAssertFalse(PermissionErrors.isSandboxBlocked(NSError(domain: NSCocoaErrorDomain, code: 260)))
        XCTAssertFalse(PermissionErrors.isSandboxBlocked(AppError.saveFailed(message: "x")))
    }
}
