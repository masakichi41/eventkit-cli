import ArgumentParser
import EventKitCore

public struct ReminderCreateCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "create",
        abstract: "Create a reminder",
        discussion: """
        Pass the reminder body as JSON via one of --input-json / --input-file / --input-stdin.

        Required fields: title, listId. Run `eventkit reminder-list list` to find listId.

        Minimal JSON:
          {"title": "Buy milk", "listId": "LIST_ID"}

        Full JSON with optional fields:
          {
            "title": "Buy milk",
            "listId": "LIST_ID",
            "dueDate": "2026-05-09T14:00:00+09:00",
            "priority": "medium",
            "notes": "From the shop near the station",
            "url": "https://example.com",
            "tags": ["shopping", "home"],
            "location": {
              "title": "Supermarket",
              "latitude": 35.6895,
              "longitude": 139.6917,
              "radius": 100,
              "proximity": "enter"
            }
          }

        Field notes:
          dueDate    ISO datetime with offset (timed) or "YYYY-MM-DD" (date-only, no time).
          priority   One of: none | low | medium | high.
          tags       Stored as #tag tokens appended to notes (not Apple's native tags).
          location   Location-based (geofence) reminder. proximity is "enter" or "leave".
        """
    )

    @OptionGroup public var input: JSONInputOptions

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureReminderAccess()
            let decoded = try input.decode(ReminderCreateInput.self)
            let item = try ReminderService(provider: provider).create(input: decoded)
            OutputWriter.writeSuccess(item)
        }
    }
}
