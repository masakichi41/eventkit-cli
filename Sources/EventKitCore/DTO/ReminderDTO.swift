import EventKit
import Foundation

public struct ReminderSummaryDTO: Codable, Equatable {
    public let id: String
    public let title: String
    public let status: String
    public let priority: String
    public let dueDate: String?
    public let completedAt: String?
    public let list: ListRef

    public struct ListRef: Codable, Equatable {
        public let id: String
        public let title: String
    }

    public init(reminder: EKReminder) {
        let due = DateParsing.formatReminderDueDate(reminder.dueDateComponents)
        self.id = reminder.calendarItemIdentifier
        self.title = reminder.title
        self.status = reminder.isCompleted ? "completed" : "open"
        self.priority = Priority(eventKitValue: reminder.priority).rawValue
        self.dueDate = due.value
        self.completedAt = reminder.completionDate.map(DateParsing.formatDateTime)
        self.list = .init(id: reminder.calendar.calendarIdentifier, title: reminder.calendar.title)
    }
}

public struct ReminderDetailDTO: Codable, Equatable {
    public let id: String
    public let title: String
    public let status: String
    public let priority: String
    public let dueDate: String?
    public let hasDueTime: Bool
    public let completedAt: String?
    public let notes: String?
    public let tags: [String]
    public let url: String?
    public let recurrenceRules: [RecurrenceRuleDTO]?
    public let alarms: [AlarmDTO]?
    public let location: StructuredLocationDTO?
    public let list: ReminderSummaryDTO.ListRef

    public init(reminder: EKReminder) {
        let due = DateParsing.formatReminderDueDate(reminder.dueDateComponents)
        self.id = reminder.calendarItemIdentifier
        self.title = reminder.title
        self.status = reminder.isCompleted ? "completed" : "open"
        self.priority = Priority(eventKitValue: reminder.priority).rawValue
        self.dueDate = due.value
        self.hasDueTime = due.hasTime
        self.completedAt = reminder.completionDate.map(DateParsing.formatDateTime)
        self.notes = reminder.notes
        self.tags = TagHelper.extract(from: reminder.notes)
        self.url = reminder.url?.absoluteString

        let rules = reminder.recurrenceRules?.map(RecurrenceRuleDTO.init(rule:))
        self.recurrenceRules = (rules?.isEmpty ?? true) ? nil : rules

        let filteredAlarms = reminder.alarms?
            .filter { $0.absoluteDate == nil && $0.structuredLocation == nil }
            .map(AlarmDTO.init(alarm:))
        self.alarms = (filteredAlarms?.isEmpty ?? true) ? nil : filteredAlarms

        if let locationAlarm = reminder.alarms?.first(where: { $0.structuredLocation != nil }),
           let structured = locationAlarm.structuredLocation {
            self.location = StructuredLocationDTO(location: structured, proximity: locationAlarm.proximity)
        } else {
            self.location = nil
        }

        self.list = .init(id: reminder.calendar.calendarIdentifier, title: reminder.calendar.title)
    }
}
