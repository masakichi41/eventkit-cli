import EventKit
import Foundation

public struct AlarmDTO: Codable, Equatable {
    public let offsetMinutes: Int

    public init(alarm: EKAlarm) {
        self.offsetMinutes = Int(alarm.relativeOffset / 60)
    }
}

public struct AlarmInput: Decodable, Equatable {
    public let offsetMinutes: Int
}
