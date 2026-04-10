import EventKit
import Foundation

public struct RecurrenceRuleDTO: Codable, Equatable {
    public let frequency: String
    public let interval: Int
    public let daysOfWeek: [String]?
    public let daysOfMonth: [Int]?
    public let monthsOfYear: [Int]?
    public let end: RecurrenceEndDTO?

    public init(rule: EKRecurrenceRule) {
        switch rule.frequency {
        case .daily: self.frequency = "daily"
        case .weekly: self.frequency = "weekly"
        case .monthly: self.frequency = "monthly"
        case .yearly: self.frequency = "yearly"
        @unknown default: self.frequency = "unknown"
        }

        self.interval = rule.interval

        let days = rule.daysOfTheWeek?.map(Self.dayAbbreviation)
        self.daysOfWeek = days?.isEmpty == false ? days : nil

        let monthDays = rule.daysOfTheMonth?.map { $0.intValue }
        self.daysOfMonth = monthDays?.isEmpty == false ? monthDays : nil

        let months = rule.monthsOfTheYear?.map { $0.intValue }
        self.monthsOfYear = months?.isEmpty == false ? months : nil

        self.end = rule.recurrenceEnd.map(RecurrenceEndDTO.init)
    }

    private static func dayAbbreviation(_ day: EKRecurrenceDayOfWeek) -> String {
        let abbrev: String
        switch day.dayOfTheWeek {
        case .sunday: abbrev = "SU"
        case .monday: abbrev = "MO"
        case .tuesday: abbrev = "TU"
        case .wednesday: abbrev = "WE"
        case .thursday: abbrev = "TH"
        case .friday: abbrev = "FR"
        case .saturday: abbrev = "SA"
        @unknown default: abbrev = "??"
        }
        if day.weekNumber != 0 {
            return "\(day.weekNumber)\(abbrev)"
        }
        return abbrev
    }
}

public struct RecurrenceEndDTO: Codable, Equatable {
    public let type: String
    public let count: Int?
    public let date: String?

    public init(end: EKRecurrenceEnd) {
        if let endDate = end.endDate {
            self.type = "date"
            self.count = nil
            self.date = DateParsing.formatDateTime(endDate)
        } else {
            self.type = "count"
            self.count = end.occurrenceCount
            self.date = nil
        }
    }
}
