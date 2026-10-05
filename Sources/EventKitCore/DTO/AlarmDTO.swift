import EventKit
import Foundation

/// A time-based alarm. Exactly one of the two fields is set:
/// - `offsetMinutes`: relative to the event start / the reminder's due date.
/// - `absoluteDate`: a fixed instant.
public struct AlarmDTO: Codable, Equatable {
    public let offsetMinutes: Int?
    public let absoluteDate: String?

    public init(alarm: EKAlarm) {
        if let absoluteDate = alarm.absoluteDate {
            self.offsetMinutes = nil
            self.absoluteDate = DateParsing.formatDateTime(absoluteDate)
        } else {
            self.offsetMinutes = Int(alarm.relativeOffset / 60)
            self.absoluteDate = nil
        }
    }

    /// Time-based alarms of `item` (geofence alarms excluded), or nil when there
    /// are none.
    static func timeAlarms(of item: EKCalendarItem) -> [AlarmDTO]? {
        let alarms = item.alarms?
            .filter { $0.structuredLocation == nil }
            .map(AlarmDTO.init(alarm:))
        return (alarms?.isEmpty ?? true) ? nil : alarms
    }
}

/// Input form of a time-based alarm: exactly one of `offsetMinutes` (negative =
/// before) or `absoluteDate` (ISO 8601 with offset, or a datetime relative token).
public struct AlarmInput: Decodable, Equatable {
    public let offsetMinutes: Int?
    public let absoluteDate: String?
}
