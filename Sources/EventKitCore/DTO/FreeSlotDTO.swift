import Foundation

public struct FreeSlotDTO: Codable, Equatable {
    public let start: String
    public let end: String
    public let durationMinutes: Int

    public init(start: Date, end: Date) {
        self.start = DateParsing.formatDateTime(start)
        self.end = DateParsing.formatDateTime(end)
        self.durationMinutes = Int(end.timeIntervalSince(start) / 60)
    }
}
