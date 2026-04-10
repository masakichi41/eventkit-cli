import Foundation

public struct SuccessEnvelope<T: Encodable>: Encodable {
    public let ok = true
    public let item: T

    public init(item: T) {
        self.item = item
    }
}

public struct ListEnvelope<T: Encodable>: Encodable {
    public let ok = true
    public let items: [T]
    public let count: Int
    public let hasMore: Bool?

    public init(items: [T], count: Int, hasMore: Bool? = nil) {
        self.items = items
        self.count = count
        self.hasMore = hasMore
    }
}

public struct DeleteEnvelope: Encodable {
    public let ok = true
    public let deletedId: String

    public init(deletedId: String) {
        self.deletedId = deletedId
    }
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
        public let details: [String: String]?

        public init(code: String, message: String, details: [String: String]? = nil) {
            self.code = code
            self.message = message
            self.details = details
        }
    }
}
