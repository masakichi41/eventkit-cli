import EventKit
import Foundation

public struct EventSummaryDTO: Codable, Equatable {
    public let id: String
    public let occurrenceDate: String
    public let title: String
    public let allDay: Bool
    public let isRecurring: Bool
    public let start: String
    public let end: String
    public let location: String?
    public let calendar: CalendarRef

    public struct CalendarRef: Codable, Equatable {
        public let id: String
        public let title: String
    }

    public init(event: EKEvent) {
        let startDate = event.startDate ?? .distantPast
        let endDate = event.endDate ?? startDate
        let occurrence = event.occurrenceDate ?? startDate
        let recurring = !(event.recurrenceRules?.isEmpty ?? true)
        self.id = event.calendarItemIdentifier
        self.occurrenceDate = DateParsing.formatEventOccurrenceDate(startDate: occurrence, allDay: event.isAllDay)
        self.title = event.title ?? ""
        self.allDay = event.isAllDay
        self.isRecurring = recurring
        self.start = DateParsing.formatEventStart(startDate, allDay: event.isAllDay)
        self.end = DateParsing.formatEventEnd(endDate, allDay: event.isAllDay)
        self.location = event.location
        self.calendar = .init(id: event.calendar.calendarIdentifier, title: event.calendar.title)
    }
}

public struct EventDetailDTO: Codable, Equatable {
    public let id: String
    public let occurrenceDate: String
    public let title: String
    public let allDay: Bool
    public let isRecurring: Bool
    public let start: String
    public let end: String
    public let location: String?
    public let notes: String?
    public let url: String?
    public let calendar: EventSummaryDTO.CalendarRef

    public init(event: EKEvent) {
        let startDate = event.startDate ?? .distantPast
        let endDate = event.endDate ?? startDate
        let occurrence = event.occurrenceDate ?? startDate
        let recurring = !(event.recurrenceRules?.isEmpty ?? true)
        self.id = event.calendarItemIdentifier
        self.occurrenceDate = DateParsing.formatEventOccurrenceDate(startDate: occurrence, allDay: event.isAllDay)
        self.title = event.title ?? ""
        self.allDay = event.isAllDay
        self.isRecurring = recurring
        self.start = DateParsing.formatEventStart(startDate, allDay: event.isAllDay)
        self.end = DateParsing.formatEventEnd(endDate, allDay: event.isAllDay)
        self.location = event.location
        self.notes = event.notes
        self.url = event.url?.absoluteString
        self.calendar = .init(id: event.calendar.calendarIdentifier, title: event.calendar.title)
    }
}
