import ArgumentParser
import EventKitCore

public struct EventCreateCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "create",
        abstract: "Create an event",
        discussion: """
        Pass the event body as JSON via one of --input-json / --input-file / --input-stdin.

        Required fields: title, calendarId, start, end. Run `eventkit calendar list` for calendarId.

        Timed event JSON:
          {
            "title": "Weekly Sync",
            "calendarId": "CALENDAR_ID",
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
          alarms              Relative offsets in minutes, e.g. -15 = 15 min before start.
          location            Free-text place name.
          structuredLocation  Map-pin location (title + lat/lng, radius optional). Can be used with location.
        """
    )

    @OptionGroup public var input: JSONInputOptions

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureCalendarAccess()
            let decoded = try input.decode(EventCreateInput.self)
            let item = try EventService(provider: provider).create(input: decoded)
            OutputWriter.writeSuccess(item)
        }
    }
}
