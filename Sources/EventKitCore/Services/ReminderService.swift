import EventKit
import Foundation

public struct ReminderService {
    public let provider: EventStoreProviding

    private var store: EKEventStore { provider.store }

    public init(provider: EventStoreProviding) {
        self.provider = provider
    }

    public func list(
        listIds: [String],
        status: String,
        query: String?,
        priorities: [String],
        tags: [String],
        dueStart: Date?,
        dueEnd: Date?,
        limit: Int,
        offset: Int
    ) async throws -> (items: [ReminderSummaryDTO], count: Int) {
        let calendars = try store.calendars(matchingIdentifiers: listIds, for: .reminder)
        let normalizedStatus = try normalizeReminderStatus(status)
        let normalizedPriorities = try Set(priorities.map(Priority.init(validating:)))

        let reminders = try await fetchReminders(status: normalizedStatus, calendars: calendars)
        let filtered = reminders
            .filter { reminder in
                matches(reminder: reminder, query: query)
                    && matches(reminder: reminder, priorities: normalizedPriorities)
                    && matches(reminder: reminder, dueStart: dueStart, dueEnd: dueEnd)
                    && matches(reminder: reminder, tags: tags)
            }
            .sorted(by: reminderSort)

        let count = filtered.count
        let page = paginate(filtered, limit: limit, offset: offset)
        return (page.map(ReminderSummaryDTO.init), count)
    }

    /// Fetches open reminders and partitions them for an agenda view of a single day.
    ///
    /// - `due`: reminders whose due date falls within `[rangeStart, rangeEnd)` (half-open).
    /// - `overdue`: reminders whose due date is strictly before `rangeStart`.
    ///
    /// Both groups are sorted by due date ascending. Reminders without a due date are
    /// excluded from both groups. Each group reports its total count before truncation
    /// so callers can apply a cap and still detect overflow.
    public func agenda(
        listIds: [String],
        rangeStart: Date,
        rangeEnd: Date
    ) async throws -> (due: (items: [ReminderSummaryDTO], count: Int), overdue: (items: [ReminderSummaryDTO], count: Int)) {
        let calendars = try store.calendars(matchingIdentifiers: listIds, for: .reminder)
        let reminders = try await fetchReminders(status: "open", calendars: calendars)

        var due: [EKReminder] = []
        var overdue: [EKReminder] = []
        for reminder in reminders {
            guard let comparisonDate = DateParsing.comparisonDate(forReminderDueDate: reminder.dueDateComponents) else {
                continue
            }
            if comparisonDate < rangeStart {
                overdue.append(reminder)
            } else if comparisonDate < rangeEnd {
                due.append(reminder)
            }
        }

        due.sort(by: reminderSort)
        overdue.sort(by: reminderSort)

        return (
            due: (due.map(ReminderSummaryDTO.init), due.count),
            overdue: (overdue.map(ReminderSummaryDTO.init), overdue.count)
        )
    }

    public func get(id: String) throws -> ReminderDetailDTO {
        try ReminderDetailDTO(reminder: resolveReminder(id: id))
    }

    /// Create a reminder, guarding against accidental duplicates.
    ///
    /// A duplicate is an existing **open** reminder in the same list with the same
    /// title (trimmed, case-insensitive) and the same due date (both nil counts as
    /// a match; date-only and timed due dates are distinct). When one is found:
    /// - `.warn`: the new reminder is still created and a warning is attached.
    /// - `.skip`: nothing is created and the existing reminder is returned with
    ///   `skipped == true`.
    ///
    /// With a `dedupeKey`, the title / due-date rule is replaced: a duplicate is
    /// an open reminder in any list whose notes contain the key as a token, and
    /// the key is written into the new reminder's notes.
    public func create(
        input: ReminderCreateInput,
        ifDuplicate policy: DuplicatePolicy,
        dedupeKey rawDedupeKey: String? = nil
    ) async throws -> CreateResult<ReminderDetailDTO> {
        let calendar = try resolveReminderCalendarForWrite(id: input.listId, title: input.listTitle)
        let inputDue = try input.dueDate.map { try DateParsing.parseReminderDueDateAllowingRelative($0) }
        let dedupeKey = try rawDedupeKey.map(DedupeKey.validate)

        let existing: EKReminder?
        let message: String
        if let dedupeKey {
            existing = try await findDuplicate(dedupeKey: dedupeKey)
            message = "An open reminder with the same dedupe key already exists."
        } else {
            existing = try await findDuplicate(title: input.title, dueDate: inputDue, in: calendar)
            message = "A reminder with the same title and due date already exists in this list."
        }

        if let existing {
            let warning = Warning(
                code: duplicateSuspectedCode,
                duplicateOf: existing.calendarItemIdentifier,
                message: message
            )
            if policy == .skip {
                return CreateResult(item: ReminderDetailDTO(reminder: existing), warning: warning, skipped: true)
            }
            let reminder = try prepareReminder(from: input, dedupeKey: dedupeKey)
            try save(reminder)
            return CreateResult(item: ReminderDetailDTO(reminder: reminder), warning: warning, skipped: false)
        }

        let reminder = try prepareReminder(from: input, dedupeKey: dedupeKey)
        try save(reminder)
        return CreateResult(item: ReminderDetailDTO(reminder: reminder))
    }

    /// Returns the first open reminder in any list whose notes carry `dedupeKey`.
    private func findDuplicate(dedupeKey: String) async throws -> EKReminder? {
        let openReminders = try await fetchReminders(status: "open", calendars: nil)
        return openReminders.first { DedupeKey.notes($0.notes, contain: dedupeKey) }
    }

    /// Returns the first open reminder in `calendar` whose title and due date
    /// match, or `nil` when there is no suspected duplicate.
    private func findDuplicate(
        title: String,
        dueDate: DateValue?,
        in calendar: EKCalendar
    ) async throws -> EKReminder? {
        let openReminders = try await fetchReminders(status: "open", calendars: [calendar])
        return openReminders.first { candidate in
            DuplicateMatcher.titlesMatch(candidate.title, title)
                && DuplicateMatcher.dueDatesMatch(
                    DuplicateMatcher.dueDateValue(from: candidate.dueDateComponents),
                    dueDate
                )
        }
    }

    /// Maximum number of items accepted in a single batch `create` request.
    public static let maxBatchCreateItems = 50

    /// Creates multiple reminders in one call.
    ///
    /// Validation-first / atomic-on-validation: every item is fully validated
    /// (required fields, listId resolution, dueDate/url/priority/location parsing)
    /// before anything is saved. If any item fails validation, nothing is created
    /// and the thrown `INVALID_ARGUMENT` carries the offending `itemIndex` and a
    /// `items[N]: <reason>` message.
    ///
    /// The save phase has no transaction in EventKit, so it is best-effort: each
    /// prepared reminder is saved in order, and if a save fails partway the thrown
    /// `SAVE_FAILED` reports the IDs already created in `createdIds`.
    /// Returns the created DTOs in input order.
    public func create(inputs: [ReminderCreateInput]) throws -> [ReminderDetailDTO] {
        guard !inputs.isEmpty else {
            throw AppError.invalidArgument(
                message: "items must contain at least 1 reminder"
            )
        }
        guard inputs.count <= Self.maxBatchCreateItems else {
            throw AppError.invalidArgument(
                message: "items must contain at most \(Self.maxBatchCreateItems) reminders (got \(inputs.count))"
            )
        }

        // Validation pass: prepare every reminder up front. A single failure
        // aborts the whole batch before any reminder is saved, tagging the error
        // with the 0-based index of the offending item.
        var prepared: [EKReminder] = []
        prepared.reserveCapacity(inputs.count)
        for (index, input) in inputs.enumerated() {
            do {
                prepared.append(try prepareReminder(from: input))
            } catch let error as AppError {
                throw indexedItemError(error, itemIndex: index)
            }
        }

        // Save pass: best-effort. EventKit offers no batch transaction, so a
        // failure midway leaves earlier reminders persisted; report their IDs.
        var createdIds: [String] = []
        var created: [ReminderDetailDTO] = []
        created.reserveCapacity(prepared.count)
        for reminder in prepared {
            do {
                try store.save(reminder, commit: true)
            } catch {
                throw AppError.saveFailed(
                    message: "Failed to save reminder (created \(createdIds.count) of \(prepared.count) before failure)",
                    details: ErrorDetails(["createdIds": .stringArray(createdIds)])
                )
            }
            createdIds.append(reminder.calendarItemIdentifier)
            created.append(ReminderDetailDTO(reminder: reminder))
        }

        return created
    }

    /// Builds and fully validates an in-memory `EKReminder` from input without
    /// saving it. Shared by single and batch create so the two paths validate
    /// identically.
    private func prepareReminder(from input: ReminderCreateInput, dedupeKey: String? = nil) throws -> EKReminder {
        let calendar = try resolveReminderCalendarForWrite(id: input.listId, title: input.listTitle)
        let reminder = EKReminder(eventStore: store)
        reminder.calendar = calendar
        reminder.title = input.title
        let notes = dedupeKey.map { DedupeKey.appending($0, to: input.notes) } ?? input.notes
        reminder.notes = TagHelper.inject(tags: input.tags, into: notes)
        reminder.url = try ServiceSupport.parseURL(input.url, fieldName: "url")
        reminder.priority = try parsePriority(input.priority).eventKitValue

        if let dueDate = input.dueDate {
            reminder.dueDateComponents = try DateParsing.reminderDueDateComponents(
                from: DateParsing.parseReminderDueDateAllowingRelative(dueDate)
            )
        }

        if let location = input.location {
            reminder.addAlarm(try makeLocationAlarm(from: location))
        }

        if let alarms = input.alarms {
            AlarmHelpers.replaceTimeAlarms(with: try AlarmHelpers.makeAlarms(alarms), on: reminder)
            try ensureRelativeAlarmsHaveDueTime(reminder)
        }

        return reminder
    }

    /// A relative alarm fires at an offset from the due date, so it needs a due
    /// date with a time. A date-only or missing due date has no instant to
    /// offset from.
    private func ensureRelativeAlarmsHaveDueTime(_ reminder: EKReminder) throws {
        guard AlarmHelpers.hasRelativeTimeAlarm(reminder) else { return }
        if let due = reminder.dueDateComponents, DateParsing.hasTimeComponents(due) {
            return
        }
        throw AppError.invalidArgument(
            message: "offsetMinutes alarms need a reminder dueDate with a time",
            details: ["field": "alarms"],
            hint: "Give dueDate as ISO 8601 with offset (e.g. 2026-05-09T23:59:00+09:00), use {\"absoluteDate\": \"...\"} alarms, or clear alarms with null."
        )
    }

    /// Re-wraps a per-item validation failure so the caller learns which item in
    /// the batch was rejected: prefixes the message with `items[N]:` and attaches
    /// `itemIndex` to the error details (preserving any existing details such as
    /// `field`).
    private func indexedItemError(_ error: AppError, itemIndex: Int) -> AppError {
        var values = error.details?.values ?? [:]
        values["itemIndex"] = .string(String(itemIndex))
        let details = ErrorDetails(values)
        let message = "items[\(itemIndex)]: \(error.message)"
        // Surface batch item failures as INVALID_ARGUMENT regardless of the
        // underlying validation error code, since from the caller's perspective
        // the batch input as a whole is invalid.
        return .invalidArgument(message: message, details: details, hint: error.hint)
    }

    public func update(id: String, patch: ReminderUpdatePatch) throws -> ReminderDetailDTO {
        try Patchable.rejectNull(patch.title, field: "title")
        let reminder = try resolveReminder(id: id)
        try ensureWritable(reminder.calendar)

        if let title = patch.title?.value {
            reminder.title = title
        }

        if let dueDate = patch.dueDate {
            if dueDate.isNull {
                reminder.dueDateComponents = nil
            } else if let rawValue = dueDate.value {
                reminder.dueDateComponents = DateParsing.reminderDueDateComponents(
                    from: try DateParsing.parseReminderDueDateAllowingRelative(rawValue)
                )
            }
        }

        if patch.notes != nil || patch.tags != nil {
            let targetBody: String?
            if let notesPatch = patch.notes {
                targetBody = TagHelper.strip(from: notesPatch.value)
            } else {
                targetBody = TagHelper.strip(from: reminder.notes)
            }
            let targetTags: [String]
            if let tagsPatch = patch.tags {
                targetTags = tagsPatch.value ?? []
            } else {
                targetTags = TagHelper.extract(from: reminder.notes)
            }
            reminder.notes = TagHelper.inject(tags: targetTags, into: targetBody)
        }

        if let priority = patch.priority {
            reminder.priority = try parsePriority(priority.value).eventKitValue
        }

        if let url = patch.url {
            reminder.url = try ServiceSupport.parseURL(url.value, fieldName: "url")
        }

        if patch.listId?.value != nil && patch.listTitle?.value != nil {
            throw AppError.invalidArgument(
                message: "listId and listTitle are mutually exclusive; specify only one"
            )
        }

        if let listId = patch.listId {
            if listId.isNull {
                throw AppError.invalidArgument(message: "listId cannot be null")
            }
            if let value = listId.value {
                reminder.calendar = try resolveReminderCalendar(id: value, writableRequired: true)
            }
        }

        if let listTitle = patch.listTitle {
            if listTitle.isNull {
                throw AppError.invalidArgument(message: "listTitle cannot be null")
            }
            if let value = listTitle.value {
                reminder.calendar = try resolveWritableReminderCalendar(byTitle: value)
            }
        }

        if let location = patch.location {
            removeLocationAlarms(from: reminder)
            if let value = location.value {
                reminder.addAlarm(try makeLocationAlarm(from: value))
            }
        }

        if let alarms = patch.alarms {
            AlarmHelpers.replaceTimeAlarms(with: try AlarmHelpers.makeAlarms(alarms.value ?? []), on: reminder)
        }

        // Only checked when the patch touches alarms or the due date, so an
        // unrelated update never fails on alarms set elsewhere (e.g. the
        // Reminders app).
        if patch.alarms != nil || patch.dueDate != nil {
            try ensureRelativeAlarmsHaveDueTime(reminder)
        }

        try save(reminder)
        return ReminderDetailDTO(reminder: reminder)
    }

    public func complete(id: String) throws -> ReminderDetailDTO {
        let reminder = try resolveReminder(id: id)
        try ensureWritable(reminder.calendar)
        markCompleted(reminder, completed: true)
        try save(reminder)
        return ReminderDetailDTO(reminder: reminder)
    }

    public func uncomplete(id: String) throws -> ReminderDetailDTO {
        let reminder = try resolveReminder(id: id)
        try ensureWritable(reminder.calendar)
        markCompleted(reminder, completed: false)
        try save(reminder)
        return ReminderDetailDTO(reminder: reminder)
    }

    /// Marks every reminder identified by `ids` as completed.
    ///
    /// Atomic resolution: all IDs are resolved first. If any ID cannot be found,
    /// `NOT_FOUND` is thrown with the missing IDs and nothing is modified or saved.
    /// Returns the resulting DTOs in the order of the deduplicated input.
    public func complete(ids: [String]) throws -> [ReminderDetailDTO] {
        try setCompleted(ids: ids, completed: true)
    }

    /// Marks every reminder identified by `ids` as not completed.
    ///
    /// Atomic resolution: all IDs are resolved first. If any ID cannot be found,
    /// `NOT_FOUND` is thrown with the missing IDs and nothing is modified or saved.
    /// Returns the resulting DTOs in the order of the deduplicated input.
    public func uncomplete(ids: [String]) throws -> [ReminderDetailDTO] {
        try setCompleted(ids: ids, completed: false)
    }

    private func setCompleted(ids: [String], completed: Bool) throws -> [ReminderDetailDTO] {
        let uniqueIds = ids.deduplicatedPreservingOrder()
        guard !uniqueIds.isEmpty else {
            throw AppError.invalidArgument(message: "At least one --id is required")
        }

        // Resolve every reminder up front so that a single missing ID aborts the
        // whole batch before any mutation or save happens.
        var resolved: [EKReminder] = []
        var missingIds: [String] = []
        for id in uniqueIds {
            if let reminder = store.calendarItem(withIdentifier: id) as? EKReminder {
                resolved.append(reminder)
            } else {
                missingIds.append(id)
            }
        }

        guard missingIds.isEmpty else {
            throw AppError.notFound(
                message: "One or more reminders were not found",
                details: ErrorDetails(["missingIds": .stringArray(missingIds)])
            )
        }

        // Validate writability for all targets before changing anything.
        for reminder in resolved {
            try ensureWritable(reminder.calendar)
        }

        for reminder in resolved {
            markCompleted(reminder, completed: completed)
            try save(reminder)
        }

        return resolved.map(ReminderDetailDTO.init)
    }

    private func markCompleted(_ reminder: EKReminder, completed: Bool) {
        reminder.isCompleted = completed
        reminder.completionDate = completed ? Date() : nil
    }

    public func delete(id: String) throws -> (id: String, item: ReminderDetailDTO?) {
        let reminder = try resolveReminder(id: id)
        try ensureWritable(reminder.calendar)
        // Snapshot before removal so the response can report what was deleted.
        let snapshot = ReminderDetailDTO(reminder: reminder)
        do {
            try store.remove(reminder, commit: true)
            return (id, snapshot)
        } catch {
            throw AppError.saveFailed(message: "Failed to delete reminder")
        }
    }

    private func fetchReminders(status: String, calendars: [EKCalendar]?) async throws -> [EKReminder] {
        switch status {
        case "open":
            return try await fetch(matching: store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: calendars))
        case "completed":
            return try await fetch(matching: store.predicateForCompletedReminders(withCompletionDateStarting: nil, ending: nil, calendars: calendars))
        case "all":
            let open = try await fetch(matching: store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: calendars))
            let completed = try await fetch(matching: store.predicateForCompletedReminders(withCompletionDateStarting: nil, ending: nil, calendars: calendars))
            var seen = Set<String>()
            return (open + completed).filter { seen.insert($0.calendarItemIdentifier).inserted }
        default:
            throw AppError.invalidArgument(message: "status must be one of: open, completed, all")
        }
    }

    private func fetch(matching predicate: NSPredicate) async throws -> [EKReminder] {
        try await withCheckedThrowingContinuation { continuation in
            store.fetchReminders(matching: predicate) { reminders in
                if let reminders {
                    // EKReminder is not Sendable. The array is handed off from
                    // EventKit's callback queue and never touched there again.
                    nonisolated(unsafe) let fetched = reminders
                    continuation.resume(returning: fetched)
                } else {
                    continuation.resume(throwing: AppError.internalError(message: "Failed to fetch reminders"))
                }
            }
        }
    }

    private func resolveReminder(id: String) throws -> EKReminder {
        guard let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else {
            throw AppError.notFound(message: "Reminder was not found")
        }
        return reminder
    }

    private func resolveReminderCalendar(id: String, writableRequired: Bool) throws -> EKCalendar {
        guard let calendar = store.calendar(withIdentifier: id, for: .reminder), calendar.type != .subscription else {
            throw AppError.notFound(
                message: "Reminder list was not found",
                details: ["listId": id],
                hint: "listId must be a reminder list ID from 'reminder-list list' (calendar IDs from 'calendar list' are not accepted)."
            )
        }
        if writableRequired {
            try ensureWritable(calendar)
        }
        return calendar
    }

    private func resolveReminderCalendarForWrite(id: String?, title: String?) throws -> EKCalendar {
        switch (id, title) {
        case (nil, nil):
            throw AppError.invalidArgument(
                message: "Either listId or listTitle is required",
                hint: "Pass listId from 'reminder-list list', or listTitle to match a writable list by name."
            )
        case (.some, .some):
            throw AppError.invalidArgument(
                message: "listId and listTitle are mutually exclusive; specify only one"
            )
        case (.some(let id), nil):
            return try resolveReminderCalendar(id: id, writableRequired: true)
        case (nil, .some(let title)):
            return try resolveWritableReminderCalendar(byTitle: title)
        }
    }

    private func resolveWritableReminderCalendar(byTitle title: String) throws -> EKCalendar {
        let writable = store.calendars(for: .reminder).filter {
            $0.type != .subscription && $0.allowsContentModifications
        }
        let match = try TitleMatcher.matchOne(
            title: title,
            among: writable.map { TitleMatcher.Candidate(id: $0.calendarIdentifier, title: $0.title) },
            entityLabel: "Reminder list",
            idFieldName: "listId"
        )
        guard let calendar = store.calendar(withIdentifier: match.id) else {
            throw AppError.notFound(message: "Reminder list was not found")
        }
        return calendar
    }

    /// Resolves `--list-title` filters to list IDs. Several same-named lists
    /// all match (read filter semantics); an unknown title is an error with
    /// candidates attached rather than a silently empty result.
    public func reminderListIds(matchingTitles titles: [String]) throws -> [String] {
        guard !titles.isEmpty else { return [] }
        let all = store.calendars(for: .reminder)
            .filter { $0.type != .subscription }
            .map { TitleMatcher.Candidate(id: $0.calendarIdentifier, title: $0.title) }
        var ids: [String] = []
        for title in titles {
            let matches = try TitleMatcher.matchAll(title: title, among: all, entityLabel: "Reminder list")
            ids.append(contentsOf: matches.map(\.id))
        }
        return ids
    }

    private func normalizeReminderStatus(_ status: String) throws -> String {
        switch status {
        case "open", "completed", "all":
            return status
        default:
            throw AppError.invalidArgument(message: "status must be one of: open, completed, all")
        }
    }

    private func matches(reminder: EKReminder, query: String?) -> Bool {
        guard let query, !query.isEmpty else { return true }
        let fields: [String] = [
            reminder.title ?? "",
            reminder.notes ?? "",
            reminder.url?.absoluteString ?? "",
        ]
        return fields.contains { $0.localizedCaseInsensitiveContains(query) }
    }

    private func matches(reminder: EKReminder, priorities: Set<Priority>) -> Bool {
        guard !priorities.isEmpty else { return true }
        return priorities.contains(Priority(eventKitValue: reminder.priority))
    }

    private func matches(reminder: EKReminder, tags: [String]) -> Bool {
        guard !tags.isEmpty else { return true }
        let reminderTags = Set(TagHelper.extract(from: reminder.notes))
        return tags.allSatisfy { reminderTags.contains($0) }
    }

    private func matches(reminder: EKReminder, dueStart: Date?, dueEnd: Date?) -> Bool {
        Self.dueDate(reminder.dueDateComponents, isWithin: dueStart, dueEnd)
    }

    /// `--due-start` / `--due-end` filter: the half-open range `[start, end)`,
    /// like event list and agenda. A date-only due date counts as 00:00 local
    /// time of its day, so `--due-start today --due-end tomorrow` matches only
    /// today's reminders. With any bound set, reminders without a due date are
    /// excluded.
    static func dueDate(_ components: DateComponents?, isWithin start: Date?, _ end: Date?) -> Bool {
        guard start != nil || end != nil else { return true }
        guard let comparisonDate = DateParsing.comparisonDate(forReminderDueDate: components) else {
            return false
        }
        if let start, comparisonDate < start {
            return false
        }
        if let end, comparisonDate >= end {
            return false
        }
        return true
    }

    private func reminderSort(_ lhs: EKReminder, _ rhs: EKReminder) -> Bool {
        let lhsDate = DateParsing.comparisonDate(forReminderDueDate: lhs.dueDateComponents)
        let rhsDate = DateParsing.comparisonDate(forReminderDueDate: rhs.dueDateComponents)
        switch (lhsDate, rhsDate) {
        case let (left?, right?):
            if left != right { return left < right }
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        case (_?, nil):
            return true
        case (nil, _?):
            return false
        case (nil, nil):
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }
    }

    private func paginate<T>(_ items: [T], limit: Int, offset: Int) -> [T] {
        guard offset < items.count else { return [] }
        return Array(items.dropFirst(offset).prefix(limit))
    }

    private func parsePriority(_ rawValue: String?) throws -> Priority {
        guard let rawValue else { return .none }
        return try Priority(validating: rawValue)
    }

    private func ensureWritable(_ calendar: EKCalendar) throws {
        guard calendar.allowsContentModifications else {
            throw AppError.sourceNotWritable(message: "Target reminder list is read-only")
        }
    }

    private func save(_ reminder: EKReminder) throws {
        do {
            try store.save(reminder, commit: true)
        } catch {
            throw AppError.saveFailed(message: "Failed to save reminder")
        }
    }

    private func makeLocationAlarm(from input: StructuredLocationInput) throws -> EKAlarm {
        let proximity = try parseProximity(input.proximity)
        let alarm = EKAlarm()
        alarm.structuredLocation = ServiceSupport.makeStructuredLocation(from: input)
        alarm.proximity = proximity
        return alarm
    }

    private func parseProximity(_ raw: String?) throws -> EKAlarmProximity {
        guard let raw else {
            throw AppError.invalidArgument(message: "location.proximity is required (enter or leave)")
        }
        switch raw {
        case "enter": return .enter
        case "leave": return .leave
        default:
            throw AppError.invalidArgument(message: "location.proximity must be 'enter' or 'leave'")
        }
    }

    private func removeLocationAlarms(from reminder: EKReminder) {
        guard let alarms = reminder.alarms else { return }
        for alarm in alarms where alarm.structuredLocation != nil {
            reminder.removeAlarm(alarm)
        }
    }
}
