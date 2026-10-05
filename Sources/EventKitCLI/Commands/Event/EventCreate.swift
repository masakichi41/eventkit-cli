import ArgumentParser
import EventKitCore

public struct EventCreateCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "create",
        abstract: "Create an event",
        discussion: """
        Pass the event body as JSON via one of --input-json / --input-file / --input-stdin.

        Required fields: title, start, end, plus exactly one of calendarId / calendarTitle.
        calendarTitle matches a writable calendar by name (case-insensitive exact match);
        unknown or ambiguous titles fail with candidate ids in error.details.

        Timed event JSON:
          {
            "title": "Weekly Sync",
            "calendarTitle": "Work",
            "start": "2026-05-09T14:00:00+09:00",
            "end": "2026-05-09T14:30:00+09:00",
            "location": "Meeting Room A",
            "notes": "Agenda in Notion",
            "url": "https://example.com",
            "alarms": [{"offsetMinutes": -15}],
            "structuredLocation": {
              "title": "Shibuya Office",
              "latitude": 35.6595,
              "longitude": 139.7005,
              "radius": 50
            }
          }

        All-day event JSON (date-only):
          {"title": "Holiday", "calendarId": "CALENDAR_ID", "start": "2026-05-09", "end": "2026-05-09"}

        Field notes:
          start/end           Both ISO datetime+offset (timed), or both "YYYY-MM-DD" (all-day).
                              Mixed formats are rejected. All-day end is inclusive (single day: same date).
                              Relative tokens accepted: today | tomorrow | yesterday | +Nd | +Nh
                              (today/+Nd resolve date-only -> all-day; +Nh resolves to a timed instant).
          alarms              {"offsetMinutes": -15} = 15 min before start, or
                              {"absoluteDate": "2026-05-09T09:00:00+09:00"} = at that instant.
          location            Free-text place name.
          structuredLocation  Map-pin location (title + lat/lng, radius optional). Can be used with location.
        """
    )

    @Option(
        name: .long,
        help: "What to do when a duplicate (same title + start + end) event exists in the calendar: warn (create anyway, add a warning; default) | skip (return the existing event, create nothing)"
    )
    public var ifDuplicate: DuplicatePolicy = .warn

    @Option(
        name: .long,
        help: "Source key such as src:portal-12345 (no whitespace or '#'). Duplicates are then matched by this key in notes, in any calendar, instead of title + start + end. The key is added to the new event's notes."
    )
    public var dedupeKey: String?

    @OptionGroup public var input: JSONInputOptions

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureCalendarAccess()
            let decoded = try input.decode(EventCreateInput.self)
            let result = try EventService(provider: provider)
                .create(input: decoded, ifDuplicate: ifDuplicate, dedupeKey: dedupeKey)
            OutputWriter.writeSuccess(
                result.item,
                warning: result.warning,
                skipped: result.skipped ? true : nil
            )
        }
    }
}
