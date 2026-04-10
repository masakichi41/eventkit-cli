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
        dueStart: Date?,
        dueEnd: Date?,
        limit: Int,
        offset: Int
    ) async throws -> (items: [ReminderSummaryDTO], count: Int) {
        let calendars = resolveReminderCalendars(listIds: listIds)
        let normalizedStatus = try normalizeReminderStatus(status)
        let normalizedPriorities = try Set(priorities.map(Priority.init(validating:)))

        let reminders = try await fetchReminders(status: normalizedStatus, calendars: calendars)
        let filtered = reminders
            .filter { reminder in
                matches(reminder: reminder, query: query)
                    && matches(reminder: reminder, priorities: normalizedPriorities)
                    && matches(reminder: reminder, dueStart: dueStart, dueEnd: dueEnd)
            }
            .sorted(by: reminderSort)

        let count = filtered.count
        let page = paginate(filtered, limit: limit, offset: offset)
        return (page.map(ReminderSummaryDTO.init), count)
    }

    public func get(id: String) throws -> ReminderDetailDTO {
        try ReminderDetailDTO(reminder: resolveReminder(id: id))
    }

    public func create(input: ReminderCreateInput) throws -> ReminderDetailDTO {
        let calendar = try resolveReminderCalendar(id: input.listId, writableRequired: true)
        let reminder = EKReminder(eventStore: store)
        reminder.calendar = calendar
        reminder.title = input.title
        reminder.notes = input.notes
        reminder.url = try parseURL(input.url, fieldName: "url")
        reminder.priority = try parsePriority(input.priority).eventKitValue

        if let dueDate = input.dueDate {
            reminder.dueDateComponents = try DateParsing.reminderDueDateComponents(
                from: DateParsing.parseReminderDueDate(dueDate)
            )
        }

        try save(reminder)
        return ReminderDetailDTO(reminder: reminder)
    }

    public func update(id: String, patch: ReminderUpdatePatch) throws -> ReminderDetailDTO {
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
                    from: try DateParsing.parseReminderDueDate(rawValue)
                )
            }
        }

        if let notes = patch.notes {
            reminder.notes = notes.value
        }

        if let priority = patch.priority {
            reminder.priority = try parsePriority(priority.value).eventKitValue
        }

        if let url = patch.url {
            reminder.url = try parseURL(url.value, fieldName: "url")
        }

        if let listId = patch.listId {
            if listId.isNull {
                throw AppError.invalidArgument(message: "listId cannot be null")
            }
            if let value = listId.value {
                reminder.calendar = try resolveReminderCalendar(id: value, writableRequired: true)
            }
        }

        try save(reminder)
        return ReminderDetailDTO(reminder: reminder)
    }

    public func complete(id: String) throws -> ReminderDetailDTO {
        let reminder = try resolveReminder(id: id)
        try ensureWritable(reminder.calendar)
        reminder.isCompleted = true
        reminder.completionDate = Date()
        try save(reminder)
        return ReminderDetailDTO(reminder: reminder)
    }

    public func uncomplete(id: String) throws -> ReminderDetailDTO {
        let reminder = try resolveReminder(id: id)
        try ensureWritable(reminder.calendar)
        reminder.isCompleted = false
        reminder.completionDate = nil
        try save(reminder)
        return ReminderDetailDTO(reminder: reminder)
    }

    public func delete(id: String) throws -> String {
        let reminder = try resolveReminder(id: id)
        try ensureWritable(reminder.calendar)
        do {
            try store.remove(reminder, commit: true)
            return id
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
                    continuation.resume(returning: reminders)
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

    private func resolveReminderCalendars(listIds: [String]) -> [EKCalendar]? {
        guard !listIds.isEmpty else { return nil }
        let calendars = listIds.compactMap { store.calendar(withIdentifier: $0) }
        return calendars.isEmpty ? [] : calendars
    }

    private func resolveReminderCalendar(id: String, writableRequired: Bool) throws -> EKCalendar {
        guard let calendar = store.calendar(withIdentifier: id), calendar.type != .subscription else {
            throw AppError.notFound(message: "Reminder list was not found")
        }
        if writableRequired {
            try ensureWritable(calendar)
        }
        return calendar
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

    private func matches(reminder: EKReminder, dueStart: Date?, dueEnd: Date?) -> Bool {
        guard dueStart != nil || dueEnd != nil else { return true }
        guard let comparisonDate = DateParsing.comparisonDate(forReminderDueDate: reminder.dueDateComponents) else {
            return false
        }
        if let dueStart, comparisonDate < dueStart {
            return false
        }
        if let dueEnd, comparisonDate > dueEnd {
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

    private func parseURL(_ rawValue: String?, fieldName: String) throws -> URL? {
        guard let rawValue else { return nil }
        guard let url = URL(string: rawValue) else {
            throw AppError.invalidArgument(message: "\(fieldName) must be a valid URL")
        }
        return url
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
}
