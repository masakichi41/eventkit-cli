import ArgumentParser
import EventKitCore

public struct EventUpdateCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "update",
        abstract: "Update an event",
        discussion: """
        Pass the changes as JSON via one of --input-json / --input-file / --input-stdin.

        Update semantics (per field):
          omitted    Keep the current value.
          null       Clear the value (title / start / end / calendarId / calendarTitle cannot be null).
          array      Replace the whole array (no merge).

        Example JSON:
          {
            "title": "Weekly Sync (moved)",
            "start": "2026-05-09T15:00:00+09:00",
            "end": "2026-05-09T15:30:00+09:00",
            "location": null,
            "notes": "Updated agenda",
            "structuredLocation": {
              "title": "Shibuya Office",
              "latitude": 35.6595,
              "longitude": 139.7005
            }
          }

        Field notes:
          start/end           Both ISO datetime+offset (timed), or both "YYYY-MM-DD" (all-day).
                              Relative tokens accepted: today | tomorrow | yesterday | +Nd | +Nh.
          calendarId          Set to move the event to another calendar.
          calendarTitle       Same, but by writable calendar name (case-insensitive exact match).
                              Mutually exclusive with calendarId.
          alarms              Array of {"offsetMinutes": -15} / {"absoluteDate": "..."}; replaces all
                              time alarms, [] or null clears them.
          structuredLocation  value replaces it, null removes it (radius optional).

        Recurring events: --occurrence-date is required to pick the occurrence. The default
        span (.thisEvent) edits only that occurrence; pass --span future to also edit later ones.
          eventkit event update --id EVENT_ID --occurrence-date 2026-05-09T14:00:00+09:00 \\
            --span future --input-json '{"start": "2026-05-09T15:00:00+09:00", "end": "2026-05-09T15:30:00+09:00"}'
        """
    )

    @Option(name: .long, help: "Event ID")
    public var id: String

    @Option(name: .long, help: "Occurrence date for recurring events (required for recurring; ISO datetime+offset or YYYY-MM-DD)")
    public var occurrenceDate: String?

    @Option(name: .long, help: "Span for recurring events: this (only this occurrence, default) | future (this and later occurrences)")
    public var span: String = "this"

    @OptionGroup public var input: JSONInputOptions

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureCalendarAccess()
            let patch = try input.decode(EventUpdatePatch.self)
            let item = try EventService(provider: provider).update(
                id: id,
                occurrenceDate: occurrenceDate,
                patch: patch,
                span: span
            )
            OutputWriter.writeSuccess(item)
        }
    }
}
