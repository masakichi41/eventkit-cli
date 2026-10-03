import Foundation

/// Structured payload for the `details` field of an error envelope.
///
/// Historically `details` was a plain `[String: String]`. To allow richer values
/// (for example a list of missing IDs in a batch operation) without breaking the
/// existing string-map contract, values may now be either a single string or an
/// array of strings. String-only dictionaries encode identically to before, so
/// existing call sites and their serialized output are unchanged.
public struct ErrorDetails: Encodable, Equatable, Sendable, ExpressibleByDictionaryLiteral {
    public enum DetailValue: Encodable, Equatable, Sendable {
        case string(String)
        case stringArray([String])

        public func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .string(let value):
                try container.encode(value)
            case .stringArray(let values):
                try container.encode(values)
            }
        }
    }

    public private(set) var values: [String: DetailValue]

    public init(_ values: [String: DetailValue]) {
        self.values = values
    }

    // ExpressibleByDictionaryLiteral: keeps existing `["key": "value"]` literals
    // (all string-valued) working unchanged.
    public typealias Key = String
    public typealias Value = String

    public init(dictionaryLiteral elements: (Key, Value)...) {
        var dict: [String: DetailValue] = [:]
        for (key, value) in elements {
            dict[key] = .string(value)
        }
        self.values = dict
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: DynamicKey.self)
        for (key, value) in values {
            try container.encode(value, forKey: DynamicKey(stringValue: key))
        }
    }

    private struct DynamicKey: CodingKey {
        let stringValue: String
        let intValue: Int? = nil

        init(stringValue: String) {
            self.stringValue = stringValue
        }

        init?(intValue: Int) {
            return nil
        }
    }
}
