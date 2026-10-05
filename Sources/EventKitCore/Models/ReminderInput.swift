import Foundation

public struct ReminderCreateInput: Decodable {
    public let title: String
    public let listId: String?
    public let listTitle: String?
    public let dueDate: String?
    public let notes: String?
    public let priority: String?
    public let url: String?
    public let tags: [String]?
    public let location: StructuredLocationInput?
    public let alarms: [AlarmInput]?
}

/// The decoded form of a `reminder create` request body, which may be either a
/// single reminder object or a batch wrapper `{"items": [ ... ]}`.
///
/// Branching is driven solely by the presence of a top-level `items` key:
/// - `{"title": ..., "listId": ...}`        -> `.single`
/// - `{"items": [{...}, {...}]}`            -> `.batch`
///
/// Decode errors keep their positional coding path, so a bad field in an item
/// surfaces (via `DecodingErrorMapper`) as `items[N].<field>`, while the single
/// form decodes from the document root and reports bare `<field>` names exactly
/// as before this batch support was added.
public enum ReminderCreateRequest: Decodable {
    case single(ReminderCreateInput)
    case batch([ReminderCreateInput])

    private enum CodingKeys: String, CodingKey {
        case items
    }

    public init(from decoder: Decoder) throws {
        // Peek for an `items` key. If the body is not a JSON object at all, this
        // throws a typeMismatch with an empty coding path, which the mapper turns
        // into a clear "expected object"-style error.
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if container.contains(.items) {
            // Decoding for the `items` key keeps `items[N].<field>` in the path.
            self = .batch(try container.decode([ReminderCreateInput].self, forKey: .items))
        } else {
            // No `items` key: decode the single object from the document root so
            // the coding path stays empty and errors read as bare field names,
            // preserving the pre-batch contract.
            self = .single(try ReminderCreateInput(from: decoder))
        }
    }
}

public enum Patchable<T: Decodable>: Decodable {
    case set(T)
    case setNull

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .setNull
        } else {
            self = .set(try container.decode(T.self))
        }
    }

    public var value: T? {
        switch self {
        case .set(let value):
            return value
        case .setNull:
            return nil
        }
    }

    public var isNull: Bool {
        if case .setNull = self {
            return true
        }
        return false
    }

    /// Throws INVALID_ARGUMENT when a field that can be changed but never
    /// cleared (e.g. `title`) was sent as an explicit `null`.
    public static func rejectNull(_ patch: Patchable<T>?, field: String) throws {
        guard patch?.isNull == true else { return }
        throw AppError.invalidArgument(message: "\(field) cannot be null", details: ["field": field])
    }
}

public struct ReminderUpdatePatch: Decodable {
    public let title: Patchable<String>?
    public let dueDate: Patchable<String>?
    public let notes: Patchable<String>?
    public let priority: Patchable<String>?
    public let url: Patchable<String>?
    public let listId: Patchable<String>?
    public let listTitle: Patchable<String>?
    public let tags: Patchable<[String]>?
    public let location: Patchable<StructuredLocationInput>?
    public let alarms: Patchable<[AlarmInput]>?

    private enum CodingKeys: String, CodingKey {
        case title
        case dueDate
        case notes
        case priority
        case url
        case listId
        case listTitle
        case tags
        case location
        case alarms
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.title = try container.decodePatchableIfPresent(String.self, forKey: .title)
        self.dueDate = try container.decodePatchableIfPresent(String.self, forKey: .dueDate)
        self.notes = try container.decodePatchableIfPresent(String.self, forKey: .notes)
        self.priority = try container.decodePatchableIfPresent(String.self, forKey: .priority)
        self.url = try container.decodePatchableIfPresent(String.self, forKey: .url)
        self.listId = try container.decodePatchableIfPresent(String.self, forKey: .listId)
        self.listTitle = try container.decodePatchableIfPresent(String.self, forKey: .listTitle)
        self.tags = try container.decodePatchableIfPresent([String].self, forKey: .tags)
        self.location = try container.decodePatchableIfPresent(StructuredLocationInput.self, forKey: .location)
        self.alarms = try container.decodePatchableIfPresent([AlarmInput].self, forKey: .alarms)
    }
}

extension KeyedDecodingContainer {
    func decodePatchableIfPresent<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> Patchable<T>? {
        guard contains(key) else { return nil }
        return try decode(Patchable<T>.self, forKey: key)
    }
}
