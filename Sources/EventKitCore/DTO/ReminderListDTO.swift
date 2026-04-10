import EventKit
import Foundation

public struct SourceDTO: Codable, Equatable {
    public let id: String
    public let title: String
    public let type: String
    public let isWritable: Bool

    public init(source: EKSource) {
        self.id = source.sourceIdentifier
        self.title = source.title
        self.type = Self.sourceTypeString(source.sourceType)
        self.isWritable = source.calendars(for: .reminder).contains { $0.allowsContentModifications }
            || source.calendars(for: .event).contains { $0.allowsContentModifications }
    }

    static func sourceTypeString(_ type: EKSourceType) -> String {
        switch type {
        case .local: return "local"
        case .exchange: return "exchange"
        case .calDAV: return "caldav"
        case .mobileMe: return "mobileme"
        case .subscribed: return "subscribed"
        case .birthdays: return "birthdays"
        @unknown default: return "unknown"
        }
    }
}

public struct ReminderListDTO: Codable, Equatable {
    public let id: String
    public let title: String
    public let isWritable: Bool
    public let source: SourceDTO

    public init(calendar: EKCalendar) {
        self.id = calendar.calendarIdentifier
        self.title = calendar.title
        self.isWritable = calendar.allowsContentModifications
        self.source = SourceDTO(source: calendar.source)
    }
}

public struct ReminderListListResponse: Encodable {
    public let ok = true
    public let items: [ReminderListDTO]
    public let sources: [SourceDTO]?
    public let count: Int

    public init(items: [ReminderListDTO], sources: [SourceDTO]? = nil, count: Int) {
        self.items = items
        self.sources = sources
        self.count = count
    }
}
