import Foundation

public struct StructuredLocationInput: Decodable, Equatable {
    public let title: String
    public let latitude: Double
    public let longitude: Double
    public let radius: Double?
    public let proximity: String?
}
