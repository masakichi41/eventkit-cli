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
    public let url: String?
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
        self.url = reminder.url?.absoluteString
        self.list = .init(id: reminder.calendar.calendarIdentifier, title: reminder.calendar.title)
    }
}
