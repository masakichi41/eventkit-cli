import CoreLocation
import EventKit
import Foundation

/// Small conversions shared by the reminder / event / free-slot services.
enum ServiceSupport {
    /// Parses an optional URL string from JSON input. `nil` stays `nil`.
    static func parseURL(_ rawValue: String?, fieldName: String) throws -> URL? {
        guard let rawValue else { return nil }
        guard let url = URL(string: rawValue) else {
            throw AppError.invalidArgument(message: "\(fieldName) must be a valid URL")
        }
        return url
    }

    /// Builds an `EKStructuredLocation` (title + coordinates, optional radius).
    /// Used for event `structuredLocation` and reminder geofence alarms.
    static func makeStructuredLocation(from input: StructuredLocationInput) -> EKStructuredLocation {
        let location = EKStructuredLocation(title: input.title)
        location.geoLocation = CLLocation(latitude: input.latitude, longitude: input.longitude)
        if let radius = input.radius {
            location.radius = radius
        }
        return location
    }
}

extension EKEventStore {
    /// Looks up a calendar by ID among the calendars of one entity type.
    /// `calendar(withIdentifier:)` alone also returns calendars of the other
    /// type, so a reminder list ID would be accepted as an event calendar (and
    /// vice versa). Returns `nil` for unknown IDs and for the wrong type.
    func calendar(withIdentifier id: String, for entityType: EKEntityType) -> EKCalendar? {
        calendars(for: entityType).first { $0.calendarIdentifier == id }
    }

    /// Resolves `--calendar-id` (events) / `--list-id` (reminders) filter values
    /// for a fetch predicate. Returns `nil` (search every calendar) when no IDs
    /// were given. An ID that is unknown, or belongs to the other entity type,
    /// throws NOT_FOUND (see `TitleMatcher.matchIds`).
    func calendars(matchingIdentifiers ids: [String], for entityType: EKEntityType) throws -> [EKCalendar]? {
        guard !ids.isEmpty else { return nil }
        let all = calendars(for: entityType)
        let isEvent = entityType == .event
        let matches = try TitleMatcher.matchIds(
            ids,
            among: all.map { TitleMatcher.Candidate(id: $0.calendarIdentifier, title: $0.title) },
            entityLabel: isEvent ? "Calendar" : "Reminder list",
            optionName: isEvent ? "--calendar-id" : "--list-id"
        )
        let matchedIds = Set(matches.map(\.id))
        return all.filter { matchedIds.contains($0.calendarIdentifier) }
    }
}
