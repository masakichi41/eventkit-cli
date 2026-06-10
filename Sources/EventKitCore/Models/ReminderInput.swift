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
    }
}

extension KeyedDecodingContainer {
    func decodePatchableIfPresent<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> Patchable<T>? {
        guard contains(key) else { return nil }
        return try decode(Patchable<T>.self, forKey: key)
    }
}
