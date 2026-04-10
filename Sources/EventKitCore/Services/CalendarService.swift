import EventKit
import Foundation

public struct CalendarService {
    public let provider: EventStoreProviding

    private var store: EKEventStore { provider.store }

    public init(provider: EventStoreProviding) {
        self.provider = provider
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
