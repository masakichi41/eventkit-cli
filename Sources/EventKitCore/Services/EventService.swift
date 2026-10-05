import EventKit
import Foundation

public struct EventService {
    public let provider: EventStoreProviding

    private var store: EKEventStore { provider.store }

    public init(provider: EventStoreProviding) {
        self.provider = provider
    }

    public func list(
        start: Date,
        end: Date,
        calendarIds: [String],
        query: String?,
        limit: Int,
        offset: Int
    ) throws -> (items: [EventSummaryDTO], count: Int) {
        guard start < end else {
            throw AppError.dateRangeInvalid(message: "start must be earlier than end")
        }

        let calendars = try store.calendars(matchingIdentifiers: calendarIds, for: .event)
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: calendars)
        let filtered = store.events(matching: predicate)
            .filter { event in matches(event: event, query: query) }
            .sorted { lhs, rhs in
                if lhs.startDate != rhs.startDate { return lhs.startDate < rhs.startDate }
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }

        let count = filtered.count
        let page = Array(filtered.dropFirst(offset).prefix(limit))
        return (page.map(EventSummaryDTO.init), count)
    }

    public func get(id: String, occurrenceDate: String?) throws -> EventDetailDTO {
        try EventDetailDTO(event: resolveEvent(id: id, occurrenceDate: occurrenceDate))
    }

    /// Create an event, guarding against accidental duplicates.
    ///
    /// A duplicate is an existing event in the same calendar with the same title
    /// (trimmed, case-insensitive) and the same start and end. When one is found:
    /// - `.warn`: the new event is still created and a warning is attached.
    /// - `.skip`: nothing is created and the existing event is returned with
    ///   `skipped == true`.
    ///
    /// With a `dedupeKey`, the title / start / end rule is replaced: a duplicate
    /// is an event in any calendar, starting within a year of the new start,
    /// whose notes contain the key as a token. The key is written into the new
    /// event's notes.
    public func create(
        input: EventCreateInput,
        ifDuplicate policy: DuplicatePolicy,
        dedupeKey rawDedupeKey: String? = nil
    ) throws -> CreateResult<EventDetailDTO> {
        let calendar = try resolveEventCalendarForWrite(id: input.calendarId, title: input.calendarTitle)
        let range = try DateParsing.parseEventRangeAllowingRelative(start: input.start, end: input.end)
        let dedupeKey = try rawDedupeKey.map(DedupeKey.validate)

        let existing: EKEvent?
        let message: String
        if let dedupeKey {
            existing = findDuplicate(dedupeKey: dedupeKey, near: range.startDate)
            message = "An event with the same dedupe key already exists."
        } else {
            existing = findDuplicate(title: input.title, range: range, in: calendar)
            message = "An event with the same title and start/end already exists in this calendar."
        }

        if let existing {
            let warning = Warning(
                code: duplicateSuspectedCode,
                duplicateOf: existing.calendarItemIdentifier,
                message: message
            )
            if policy == .skip {
                return CreateResult(item: EventDetailDTO(event: existing), warning: warning, skipped: true)
            }
            let event = try buildEvent(input: input, calendar: calendar, range: range, dedupeKey: dedupeKey)
            try save(event, span: .thisEvent)
            return CreateResult(item: EventDetailDTO(event: event), warning: warning, skipped: false)
        }

        let event = try buildEvent(input: input, calendar: calendar, range: range, dedupeKey: dedupeKey)
        try save(event, span: .thisEvent)
        return CreateResult(item: EventDetailDTO(event: event))
    }

    /// Returns the first event in `calendar` whose title, start and end match, or
    /// `nil` when there is no suspected duplicate. The fetch window spans ±1 day
    /// around the new event's start, which is enough to surface any same-start
    /// candidate regardless of its duration.
    private func findDuplicate(
        title: String,
        range: EventDateRange,
        in calendar: EKCalendar
    ) -> EKEvent? {
        let windowStart = range.startDate.addingTimeInterval(-86_400)
        let windowEnd = range.startDate.addingTimeInterval(86_400)
        let predicate = store.predicateForEvents(withStart: windowStart, end: windowEnd, calendars: [calendar])
        return store.events(matching: predicate).first { candidate in
            DuplicateMatcher.titlesMatch(candidate.title ?? "", title)
                && candidate.isAllDay == range.allDay
                && DuplicateMatcher.eventDatesMatch(candidate.startDate, range.startDate)
                && DuplicateMatcher.eventDatesMatch(candidate.endDate, range.endDate)
        }
    }

    /// Returns the first event in any calendar, starting within ±1 year of
    /// `start`, whose notes carry `dedupeKey`. EventKit caps an event predicate
    /// at four years, and a source item rarely moves by more than a year.
    private func findDuplicate(dedupeKey: String, near start: Date) -> EKEvent? {
        let windowStart = start.addingTimeInterval(-365 * 86_400)
        let windowEnd = start.addingTimeInterval(365 * 86_400)
        let predicate = store.predicateForEvents(withStart: windowStart, end: windowEnd, calendars: nil)
        return store.events(matching: predicate).first { DedupeKey.notes($0.notes, contain: dedupeKey) }
    }

    private func buildEvent(
        input: EventCreateInput,
        calendar: EKCalendar,
        range: EventDateRange,
        dedupeKey: String? = nil
    ) throws -> EKEvent {
        let event = EKEvent(eventStore: store)
        event.calendar = calendar
        event.title = input.title
        event.startDate = range.startDate
        event.endDate = range.endDate
        event.isAllDay = range.allDay
        event.location = input.location
        event.notes = dedupeKey.map { DedupeKey.appending($0, to: input.notes) } ?? input.notes
        event.url = try ServiceSupport.parseURL(input.url, fieldName: "url")

        if let structured = input.structuredLocation {
            event.structuredLocation = ServiceSupport.makeStructuredLocation(from: structured)
        }

        if let alarmInputs = input.alarms {
            AlarmHelpers.replaceTimeAlarms(with: try AlarmHelpers.makeAlarms(alarmInputs), on: event)
        }

        return event
    }

    public func update(id: String, occurrenceDate: String?, patch: EventUpdatePatch, span: String = "this") throws -> EventDetailDTO {
        try Patchable.rejectNull(patch.title, field: "title")
        let event = try resolveEvent(id: id, occurrenceDate: occurrenceDate)
        try ensureWritable(event.calendar)

        if let title = patch.title?.value {
            event.title = title
        }

        if let location = patch.location {
            event.location = location.value
        }

        if let structuredLocation = patch.structuredLocation {
            if structuredLocation.isNull {
                event.structuredLocation = nil
            } else if let value = structuredLocation.value {
                event.structuredLocation = ServiceSupport.makeStructuredLocation(from: value)
            }
        }

        if let notes = patch.notes {
            event.notes = notes.value
        }

        if let url = patch.url {
            event.url = try ServiceSupport.parseURL(url.value, fieldName: "url")
        }

        if patch.calendarId?.value != nil && patch.calendarTitle?.value != nil {
            throw AppError.invalidArgument(
                message: "calendarId and calendarTitle are mutually exclusive; specify only one"
            )
        }

        if let calendarId = patch.calendarId {
            if calendarId.isNull {
                throw AppError.invalidArgument(message: "calendarId cannot be null")
            }
            if let value = calendarId.value {
                event.calendar = try resolveEventCalendar(id: value, writableRequired: true)
            }
        }

        if let calendarTitle = patch.calendarTitle {
            if calendarTitle.isNull {
                throw AppError.invalidArgument(message: "calendarTitle cannot be null")
            }
            if let value = calendarTitle.value {
                event.calendar = try resolveWritableEventCalendar(byTitle: value)
            }
        }

        let currentStart = DateParsing.formatEventStart(event.startDate, allDay: event.isAllDay)
        let currentEnd = DateParsing.formatEventEnd(event.endDate, allDay: event.isAllDay)
        let nextStart = patch.start?.value ?? currentStart
        let nextEnd = patch.end?.value ?? currentEnd

        if patch.start?.isNull == true || patch.end?.isNull == true {
            throw AppError.invalidArgument(message: "start and end cannot be null")
        }

        let range = try DateParsing.parseEventRangeAllowingRelative(start: nextStart, end: nextEnd)
        event.startDate = range.startDate
        event.endDate = range.endDate
        event.isAllDay = range.allDay

        if let alarms = patch.alarms {
            AlarmHelpers.replaceTimeAlarms(with: try AlarmHelpers.makeAlarms(alarms.value ?? []), on: event)
        }

        let ekSpan = try parseSpan(span, recurring: isRecurring(event))
        try save(event, span: ekSpan)
        return EventDetailDTO(event: event)
    }

    public func delete(id: String, occurrenceDate: String?, span: String = "this") throws -> (id: String, item: EventDetailDTO?) {
        let event = try resolveEvent(id: id, occurrenceDate: occurrenceDate)
        try ensureWritable(event.calendar)

        let ekSpan = try parseSpan(span, recurring: isRecurring(event))
        // Snapshot the resolved (occurrence-specific) event before removal.
        let snapshot = EventDetailDTO(event: event)
        do {
            try store.remove(event, span: ekSpan, commit: true)
            return (id, snapshot)
        } catch {
            throw AppError.saveFailed(message: "Failed to delete event")
        }
    }

    private func resolveEvent(id: String, occurrenceDate: String?) throws -> EKEvent {
        if let occurrenceDate {
            if let event = try resolveEventOccurrence(id: id, occurrenceDate: occurrenceDate) {
                return event
            }
            throw AppError.notFound(message: "Event was not found")
        }

        guard let event = store.event(withIdentifier: id) else {
            throw AppError.notFound(message: "Event was not found")
        }

        if isRecurring(event) {
            throw AppError.invalidArgument(message: "--occurrence-date is required for recurring events")
        }

        return event
    }

    private func resolveEventOccurrence(id: String, occurrenceDate rawValue: String) throws -> EKEvent? {
        let occurrence = try DateParsing.parseOccurrenceDate(rawValue)
        let range = try searchRange(for: occurrence)
        let predicate = store.predicateForEvents(withStart: range.start, end: range.end, calendars: nil)
        let events = store.events(matching: predicate)

        if let match = events.first(where: { event in
            event.calendarItemIdentifier == id && occurrenceMatches(event: event, requested: occurrence)
        }) {
            return match
        }

        if let fallback = store.event(withIdentifier: id), !isRecurring(fallback) {
            return fallback
        }

        return nil
    }

    private func searchRange(for occurrence: DateValue) throws -> (start: Date, end: Date) {
        switch occurrence {
        case .dateTime(let date):
            return (date.addingTimeInterval(-1), date.addingTimeInterval(60))
        case .dateOnly(let dateOnly):
            guard let start = dateOnly.startOfDay(),
                  let endDay = dateOnly.addingDays(1),
                  let end = endDay.startOfDay() else {
                throw AppError.invalidArgument(message: "occurrenceDate must be a valid date")
            }
            return (start, end)
        }
    }

    private func occurrenceMatches(event: EKEvent, requested: DateValue) -> Bool {
        let actualDate = event.occurrenceDate ?? event.startDate ?? .distantPast
        switch requested {
        case .dateTime(let date):
            return DateParsing.datesEqual(actualDate, date)
        case .dateOnly(let dateOnly):
            return event.isAllDay && DateOnly(date: actualDate) == dateOnly
        }
    }

    private func resolveEventCalendar(id: String, writableRequired: Bool) throws -> EKCalendar {
        guard let calendar = store.calendar(withIdentifier: id, for: .event) else {
            throw AppError.notFound(
                message: "Calendar was not found",
                details: ["calendarId": id],
                hint: "calendarId must be an event calendar ID from 'calendar list' (reminder list IDs are not accepted)."
            )
        }
        if writableRequired {
            try ensureWritable(calendar)
        }
        return calendar
    }

    private func resolveEventCalendarForWrite(id: String?, title: String?) throws -> EKCalendar {
        switch (id, title) {
        case (nil, nil):
            throw AppError.invalidArgument(
                message: "Either calendarId or calendarTitle is required",
                hint: "Pass calendarId from 'calendar list', or calendarTitle to match a writable calendar by name."
            )
        case (.some, .some):
            throw AppError.invalidArgument(
                message: "calendarId and calendarTitle are mutually exclusive; specify only one"
            )
        case (.some(let id), nil):
            return try resolveEventCalendar(id: id, writableRequired: true)
        case (nil, .some(let title)):
            return try resolveWritableEventCalendar(byTitle: title)
        }
    }

    private func resolveWritableEventCalendar(byTitle title: String) throws -> EKCalendar {
        let writable = store.calendars(for: .event).filter(\.allowsContentModifications)
        let match = try TitleMatcher.matchOne(
            title: title,
            among: writable.map { TitleMatcher.Candidate(id: $0.calendarIdentifier, title: $0.title) },
            entityLabel: "Calendar",
            idFieldName: "calendarId"
        )
        guard let calendar = store.calendar(withIdentifier: match.id) else {
            throw AppError.notFound(message: "Calendar was not found")
        }
        return calendar
    }

    /// Resolves `--calendar-title` filters to calendar IDs. Several same-named
    /// calendars all match (read filter semantics); an unknown title is an
    /// error with candidates attached rather than a silently empty result.
    public func eventCalendarIds(matchingTitles titles: [String]) throws -> [String] {
        guard !titles.isEmpty else { return [] }
        let all = store.calendars(for: .event)
            .map { TitleMatcher.Candidate(id: $0.calendarIdentifier, title: $0.title) }
        var ids: [String] = []
        for title in titles {
            let matches = try TitleMatcher.matchAll(title: title, among: all, entityLabel: "Calendar")
            ids.append(contentsOf: matches.map(\.id))
        }
        return ids
    }

    private func matches(event: EKEvent, query: String?) -> Bool {
        guard let query, !query.isEmpty else { return true }
        let fields = [
            event.title ?? "",
            event.notes ?? "",
            event.location ?? "",
        ]
        return fields.contains { $0.localizedCaseInsensitiveContains(query) }
    }

    private func isRecurring(_ event: EKEvent) -> Bool {
        !(event.recurrenceRules?.isEmpty ?? true)
    }

    private func ensureWritable(_ calendar: EKCalendar) throws {
        guard calendar.allowsContentModifications else {
            throw AppError.sourceNotWritable(message: "Target calendar is read-only")
        }
    }

    private func parseSpan(_ span: String, recurring: Bool) throws -> EKSpan {
        switch span {
        case "this": return .thisEvent
        case "future":
            guard recurring else { return .thisEvent }
            return .futureEvents
        default:
            throw AppError.invalidArgument(message: "span must be 'this' or 'future'")
        }
    }

    private func save(_ event: EKEvent, span: EKSpan) throws {
        do {
            try store.save(event, span: span, commit: true)
        } catch {
            throw AppError.saveFailed(message: "Failed to save event")
        }
    }
}
