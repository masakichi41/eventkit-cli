import EventKit
import Foundation

public struct ReminderListService {
    public let provider: EventStoreProviding

    private var store: EKEventStore { provider.store }

    public init(provider: EventStoreProviding) {
        self.provider = provider
    }

    public func list(writableOnly: Bool, includeSources: Bool) -> ReminderListListResponse {
        let calendars = store.calendars(for: .reminder)
            .filter { !writableOnly || $0.allowsContentModifications }
            .sorted {
                ($0.source.title, $0.title, $0.calendarIdentifier) < ($1.source.title, $1.title, $1.calendarIdentifier)
            }

        let items = calendars.map(ReminderListDTO.init)
        let sources: [SourceDTO]?
        if includeSources {
            let unique = Dictionary(grouping: calendars.map(\.source), by: \.sourceIdentifier)
                .compactMap { $0.value.first }
                .sorted { ($0.title, $0.sourceIdentifier) < ($1.title, $1.sourceIdentifier) }
                .map(SourceDTO.init)
            sources = unique
        } else {
            sources = nil
        }

        return ReminderListListResponse(items: items, sources: sources, count: items.count)
    }
}
