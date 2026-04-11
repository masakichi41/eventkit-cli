import EventKit
import Foundation

public struct FreeSlotService {
    public let provider: EventStoreProviding

    private var store: EKEventStore { provider.store }

    public init(provider: EventStoreProviding) {
        self.provider = provider
    }

    public func findFreeSlots(
        start: Date,
        end: Date,
        calendarIds: [String],
        minDuration: Int
    ) throws -> [FreeSlotDTO] {
        guard start < end else {
            throw AppError.dateRangeInvalid(message: "start must be earlier than end")
        }

        let calendars = resolveCalendars(calendarIds)
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: calendars)
        let events = store.events(matching: predicate)
            .filter { !$0.isAllDay }
            .sorted { $0.startDate < $1.startDate }

        let occupied = mergeIntervals(events.map { ($0.startDate!, $0.endDate!) })
        let minInterval = TimeInterval(minDuration * 60)

        var slots: [FreeSlotDTO] = []
        var cursor = start

        for (occStart, occEnd) in occupied {
            if occStart > cursor {
                let gap = occStart.timeIntervalSince(cursor)
                if gap >= minInterval {
                    slots.append(FreeSlotDTO(start: cursor, end: occStart))
                }
            }
            if occEnd > cursor {
                cursor = occEnd
            }
        }

        if end > cursor {
            let gap = end.timeIntervalSince(cursor)
            if gap >= minInterval {
                slots.append(FreeSlotDTO(start: cursor, end: end))
            }
        }

        return slots
    }

    private func mergeIntervals(_ intervals: [(Date, Date)]) -> [(Date, Date)] {
        guard !intervals.isEmpty else { return [] }
        var merged: [(Date, Date)] = [intervals[0]]
        for interval in intervals.dropFirst() {
            let last = merged[merged.count - 1]
            if interval.0 <= last.1 {
                merged[merged.count - 1] = (last.0, max(last.1, interval.1))
            } else {
                merged.append(interval)
            }
        }
        return merged
    }

    private func resolveCalendars(_ ids: [String]) -> [EKCalendar]? {
        guard !ids.isEmpty else { return nil }
        let calendars = ids.compactMap { store.calendar(withIdentifier: $0) }
        return calendars.isEmpty ? [] : calendars
    }
}
