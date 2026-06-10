import Foundation

/// What to do when `create` detects a likely duplicate of an existing item.
///
/// Lets an AI agent retry a create that may have already succeeded (e.g. after a
/// perceived timeout) without producing a second copy.
public enum DuplicatePolicy: String, CaseIterable, Equatable {
    /// Create the item anyway, but attach a `DUPLICATE_SUSPECTED` warning.
    case warn
    /// Do not create; return the existing item (with `skipped: true`). Exit 0.
    case skip
}

/// Stable code used in the warning emitted for a suspected duplicate.
public let duplicateSuspectedCode = "DUPLICATE_SUSPECTED"

/// Outcome of a create call that participated in duplicate checking.
///
/// - `item`: the newly-created item (warn / no-duplicate) or the pre-existing
///   item that was returned instead of creating a copy (skip).
/// - `warning`: present when a duplicate was suspected.
/// - `skipped`: `true` when no item was created and `item` is the existing one.
public struct CreateResult<Item> {
    public let item: Item
    public let warning: Warning?
    public let skipped: Bool

    public init(item: Item, warning: Warning? = nil, skipped: Bool = false) {
        self.item = item
        self.warning = warning
        self.skipped = skipped
    }
}

/// Pure comparison helpers used by the create-time duplicate guard.
///
/// These take primitive values (titles, due-date components, dates) rather than
/// live EventKit objects so the matching rules can be unit-tested without a real
/// store. The Service layer fetches candidate items and applies these.
public enum DuplicateMatcher {
    /// Two titles are considered the same when, after trimming surrounding
    /// whitespace, they are equal ignoring case.
    public static func titlesMatch(_ lhs: String, _ rhs: String) -> Bool {
        normalizeTitle(lhs).caseInsensitiveCompare(normalizeTitle(rhs)) == .orderedSame
    }

    public static func normalizeTitle(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Convert reminder due-date components into a comparable `DateValue`.
    ///
    /// Returns `.dateTime` when the components carry a time, `.dateOnly`
    /// otherwise, and `nil` when there is no due date. This keeps date-only and
    /// timed due dates distinct for equality (a `2026-06-10` due date is not a
    /// duplicate of `2026-06-10T09:00:00+09:00`).
    public static func dueDateValue(from components: DateComponents?) -> DateValue? {
        guard let components else { return nil }
        if DateParsing.hasTimeComponents(components) {
            guard let date = components.date else { return nil }
            return .dateTime(date)
        }
        guard let dateOnly = DateParsing.dateOnly(from: components) else { return nil }
        return .dateOnly(dateOnly)
    }

    /// Reminder due dates match when both are absent, or both are present and
    /// equal (same kind — date-only vs timed — and same value).
    public static func dueDatesMatch(_ lhs: DateValue?, _ rhs: DateValue?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil):
            return true
        case let (left?, right?):
            return datesMatch(left, right)
        default:
            return false
        }
    }

    /// Compare two event endpoint instants for duplicate detection. `nil` on
    /// either side (an event without a start/end date) is never a match. Equality
    /// uses a 1-second tolerance to absorb sub-second storage drift.
    public static func eventDatesMatch(_ lhs: Date?, _ rhs: Date?) -> Bool {
        guard let lhs, let rhs else { return false }
        return DateParsing.datesEqual(lhs, rhs)
    }

    /// Event start/end match when they are the same kind (all-day date-only vs
    /// timed) and the same instant/day.
    public static func datesMatch(_ lhs: DateValue, _ rhs: DateValue) -> Bool {
        switch (lhs, rhs) {
        case let (.dateOnly(left), .dateOnly(right)):
            return left == right
        case let (.dateTime(left), .dateTime(right)):
            return DateParsing.datesEqual(left, right)
        default:
            return false
        }
    }
}
