import Foundation

/// Builds the `PERMISSION_DENIED` errors for calendar / reminder access.
///
/// macOS grants EventKit access to the app that launched eventkit (Terminal,
/// iTerm2, Ghostty, an IDE, ...), not to the eventkit binary itself, so every
/// hint points at that app. `details.status` tells an agent which case it hit.
public enum PermissionErrors {
    public enum Entity: Sendable {
        case calendars
        case reminders

        var label: String { self == .calendars ? "Calendar" : "Reminder" }
        var pane: String { self == .calendars ? "Calendars" : "Reminders" }
    }

    public enum Status: String, Sendable {
        /// The user turned access off for the launching app.
        case denied
        /// Blocked by a device policy (MDM / Screen Time).
        case restricted
        /// Calendars only: the app has "Add Events Only" access.
        case writeOnly
        /// Access was requested but the request returned false. Usually the
        /// permission dialog could not be shown.
        case notGranted
        /// A sandbox blocked the XPC connection to the EventKit daemons.
        case sandboxBlocked
    }

    static let launchingApps = "Terminal, iTerm2, Ghostty, ..."

    public static func error(_ status: Status, entity: Entity) -> AppError {
        let pane = "System Settings > Privacy & Security > \(entity.pane)"
        let message: String
        let hint: String
        switch status {
        case .denied:
            message = "\(entity.label) access denied"
            hint = "Access is granted to the app that launched eventkit (\(launchingApps)), not to eventkit itself. "
                + "Turn that app on in \(pane), restart the app, then retry."
        case .restricted:
            message = "\(entity.label) access is restricted by a device policy"
            hint = "Access is blocked by MDM or Screen Time and cannot be turned on in \(pane). "
                + "Ask the device administrator to allow it."
        case .writeOnly:
            message = "\(entity.label) access is write-only; full access is required"
            hint = "The app that launched eventkit (\(launchingApps)) only has \"Add Events Only\" access. "
                + "Change it to Full Access in \(pane), then retry."
        case .notGranted:
            message = "\(entity.label) access was requested but not granted"
            hint = "The permission dialog probably could not be shown (non-interactive agent, SSH, ...). "
                + "Run any eventkit command once directly from a terminal app (\(launchingApps)) to get the dialog, "
                + "or turn that app on in \(pane). Access is granted to the launching app, not to eventkit itself."
        case .sandboxBlocked:
            return sandboxBlocked()
        }
        return .permissionDenied(message: message, details: ["status": status.rawValue], hint: hint)
    }

    /// The sandbox case does not depend on the entity: both daemons are
    /// usually blocked together.
    public static func sandboxBlocked() -> AppError {
        .permissionDenied(
            message: "A sandbox blocked the connection to the Calendar / Reminders service",
            details: ["status": Status.sandboxBlocked.rawValue],
            hint: "Access may already be granted; the sandbox denied mach-lookup to com.apple.CalendarAgent / com.apple.remindd. "
                + "In Claude Code, add [\"com.apple.CalendarAgent\",\"com.apple.remindd\"] to sandbox.network.allowMachLookup "
                + "in settings, or add \"eventkit *\" to sandbox.excludedCommands."
        )
    }

    /// Whether `error` is an XPC connection failure caused by a sandbox
    /// denying mach-lookup to the EventKit daemons (NSCocoaErrorDomain 4099,
    /// "Mach error 4099", or a failed lookup of com.apple.CalendarAgent /
    /// com.apple.remindd).
    public static func isSandboxBlocked(_ error: Error) -> Bool {
        var pending: [NSError] = [error as NSError]
        var seen = 0
        while let nsError = pending.popLast(), seen < 8 {
            seen += 1
            if nsError.domain == NSCocoaErrorDomain && nsError.code == 4099 {
                return true
            }
            let text = [
                nsError.localizedDescription,
                nsError.userInfo[NSDebugDescriptionErrorKey] as? String ?? "",
            ].joined(separator: " ")
            if ["Mach error 4099", "com.apple.CalendarAgent", "com.apple.remindd"].contains(where: text.contains) {
                return true
            }
            if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError {
                pending.append(underlying)
            }
        }
        return false
    }
}
