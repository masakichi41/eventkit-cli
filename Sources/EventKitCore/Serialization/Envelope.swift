import Foundation

/// A non-fatal advisory attached to an otherwise successful response.
///
/// Currently only emitted by create commands when a likely-duplicate item is
/// detected. `duplicateOf` is the identifier of the pre-existing item the new
/// request appears to duplicate.
public struct Warning: Encodable, Equatable {
    public let code: String
    public let duplicateOf: String
    public let message: String

    public init(code: String, duplicateOf: String, message: String) {
        self.code = code
        self.duplicateOf = duplicateOf
        self.message = message
    }
}

public struct SuccessEnvelope<T: Encodable>: Encodable {
    public let ok = true
    public let item: T
    /// Non-fatal advisory (e.g. a suspected duplicate). Omitted when nil.
    public let warning: Warning?
    /// `true` when the item already existed and creation was skipped. Omitted
    /// when nil so the default success shape stays byte-for-byte unchanged.
    public let skipped: Bool?

    public init(item: T, warning: Warning? = nil, skipped: Bool? = nil) {
        self.item = item
        self.warning = warning
        self.skipped = skipped
    }

    private enum CodingKeys: String, CodingKey {
        case ok
        case item
        case warning
        case skipped
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ok, forKey: .ok)
        try container.encode(item, forKey: .item)
        // Omit `warning` / `skipped` entirely when absent so the no-duplicate
        // response remains identical to the original `{"item":...,"ok":true}`.
        try container.encodeIfPresent(warning, forKey: .warning)
        try container.encodeIfPresent(skipped, forKey: .skipped)
    }
}

/// The resolved start/end of a list query when relative date tokens were used.
/// Either side may be absent (e.g. reminder list with only `--due-start`).
/// Omitted entirely from the response when no relative token was used.
public struct ResolvedRange: Encodable, Equatable {
    public let start: String?
    public let end: String?

    public init(start: String?, end: String?) {
        self.start = start
        self.end = end
    }
}

public struct ListEnvelope<T: Encodable>: Encodable {
    public let ok = true
    public let items: [T]
    public let count: Int
    public let hasMore: Bool?
    public let resolvedRange: ResolvedRange?

    public init(items: [T], count: Int, hasMore: Bool? = nil, resolvedRange: ResolvedRange? = nil) {
        self.items = items
        self.count = count
        self.hasMore = hasMore
        self.resolvedRange = resolvedRange
    }
}

public struct AgendaEnvelope: Encodable {
    public let ok = true
    public let date: String
    public let range: Range
    public let events: [EventSummaryDTO]
    public let eventCount: Int
    public let dueReminders: [ReminderSummaryDTO]
    public let dueReminderCount: Int
    public let overdueReminders: [ReminderSummaryDTO]?
    public let overdueReminderCount: Int?

    public struct Range: Encodable {
        public let start: String
        public let end: String

        public init(start: String, end: String) {
            self.start = start
            self.end = end
        }
    }

    public init(
        date: String,
        range: Range,
        events: [EventSummaryDTO],
        eventCount: Int,
        dueReminders: [ReminderSummaryDTO],
        dueReminderCount: Int,
        overdueReminders: [ReminderSummaryDTO]?,
        overdueReminderCount: Int?
    ) {
        self.date = date
        self.range = range
        self.events = events
        self.eventCount = eventCount
        self.dueReminders = dueReminders
        self.dueReminderCount = dueReminderCount
        self.overdueReminders = overdueReminders
        self.overdueReminderCount = overdueReminderCount
    }
}

public struct DeleteEnvelope<Item: Encodable>: Encodable {
    public let ok = true
    public let deletedId: String
    public let deletedItem: Item?

    public init(deletedId: String, deletedItem: Item? = nil) {
        self.deletedId = deletedId
        self.deletedItem = deletedItem
    }

    private enum CodingKeys: String, CodingKey {
        case ok
        case deletedId
        case deletedItem
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ok, forKey: .ok)
        try container.encode(deletedId, forKey: .deletedId)
        // Omit `deletedItem` entirely when the snapshot is unavailable so the
        // response stays backward compatible (`{"ok":true,"deletedId":"..."}`).
        try container.encodeIfPresent(deletedItem, forKey: .deletedItem)
    }
}

/// Placeholder item type for delete responses that carry no snapshot.
/// Encodes to nothing on its own; only used as `DeleteEnvelope<NoDeletedItem>`'s
/// generic argument when `deletedItem` is `nil`.
public struct NoDeletedItem: Encodable {
    public init() {}
}

public struct ErrorEnvelope: Encodable {
    public let ok = false
    public let error: ErrorDetail

    public init(error: ErrorDetail) {
        self.error = error
    }

    public struct ErrorDetail: Encodable, Equatable {
        public let code: String
        public let message: String
        public let hint: String?
        public let details: ErrorDetails?

        public init(code: String, message: String, hint: String? = nil, details: ErrorDetails? = nil) {
            self.code = code
            self.message = message
            self.hint = hint
            self.details = details
        }
    }
}
