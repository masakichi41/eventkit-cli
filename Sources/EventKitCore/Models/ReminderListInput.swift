import Foundation

public struct ReminderListCreateInput: Decodable {
    public let title: String
    public let sourceId: String?
}
