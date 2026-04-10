import EventKit
import Foundation

public struct CalendarService {
    public let provider: EventStoreProviding

    private var store: EKEventStore { provider.store }

    public init(provider: EventStoreProviding) {
        self.provider = provider
    }

    public func get(id: String) throws -> CalendarDTO {
        guard let calendar = store.calendar(withIdentifier: id),
              store.calendars(for: .event).contains(where: { $0.calendarIdentifier == id }) else {
            throw AppError.notFound(message: "Calendar was not found")
        }
        return CalendarDTO(calendar: calendar)
    }

    public func list(writableOnly: Bool) -> [CalendarDTO] {
        store.calendars(for: .event)
            .filter { !writableOnly || $0.allowsContentModifications }
            .sorted {
                ($0.source.title, $0.title, $0.calendarIdentifier) < ($1.source.title, $1.title, $1.calendarIdentifier)
            }
            .map(CalendarDTO.init)
    }
}
