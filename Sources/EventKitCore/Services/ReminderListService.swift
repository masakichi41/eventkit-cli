import EventKit
import Foundation

public struct ReminderListService {
    public let provider: EventStoreProviding

    private var store: EKEventStore { provider.store }

    public init(provider: EventStoreProviding) {
        self.provider = provider
    }

    public func get(id: String) throws -> ReminderListDTO {
        guard let calendar = store.calendar(withIdentifier: id),
              store.calendars(for: .reminder).contains(where: { $0.calendarIdentifier == id }) else {
            throw AppError.notFound(message: "Reminder list was not found")
        }
        return ReminderListDTO(calendar: calendar)
    }

    public func create(input: ReminderListCreateInput) throws -> ReminderListDTO {
        let calendar = EKCalendar(for: .reminder, eventStore: store)
        calendar.title = input.title

        if let sourceId = input.sourceId {
            guard let source = store.sources.first(where: { $0.sourceIdentifier == sourceId }) else {
                throw AppError.notFound(message: "Source was not found")
            }
            calendar.source = source
        } else {
            guard let defaultCalendar = store.defaultCalendarForNewReminders(),
                  let source = defaultCalendar.source else {
                throw AppError.saveFailed(message: "No default source available for reminders")
            }
            calendar.source = source
        }

        do {
            try store.saveCalendar(calendar, commit: true)
        } catch {
            throw AppError.saveFailed(message: "Failed to create reminder list")
        }
        return ReminderListDTO(calendar: calendar)
    }

    public func delete(id: String) throws -> (id: String, item: ReminderListDTO?) {
        guard let calendar = store.calendar(withIdentifier: id),
              store.calendars(for: .reminder).contains(where: { $0.calendarIdentifier == id }) else {
            throw AppError.notFound(message: "Reminder list was not found")
        }
        guard calendar.allowsContentModifications else {
            throw AppError.sourceNotWritable(message: "Target reminder list is read-only")
        }
        // Snapshot before removal so the response can report what was deleted.
        let snapshot = ReminderListDTO(calendar: calendar)
        do {
            try store.removeCalendar(calendar, commit: true)
            return (id, snapshot)
        } catch {
            throw AppError.saveFailed(message: "Failed to delete reminder list")
        }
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
