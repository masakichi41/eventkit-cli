import ArgumentParser
import EventKitCore

public struct ReminderUpdateCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "update",
        abstract: "Update a reminder",
        discussion: """
        Pass the changes as JSON via one of --input-json / --input-file / --input-stdin.

        Update semantics (per field):
          omitted    Keep the current value.
          null       Clear the value (title / listId / listTitle cannot be null).
          array      Replace the whole array (no merge).
        Completion is changed with `reminder complete` / `reminder uncomplete`, not here.

        Example JSON:
          {
            "title": "Buy milk and eggs",
            "dueDate": null,
            "notes": "Drugstore is fine too",
            "priority": "high",
            "url": null,
            "listId": "NEW_LIST_ID",
            "tags": ["shopping"],
            "alarms": [{"offsetMinutes": -180}],
            "location": null
          }

        Field notes:
          dueDate    ISO datetime with offset (timed), "YYYY-MM-DD" (date-only), or a
                     relative token: today | tomorrow | yesterday | +Nd.
          priority   One of: none | low | medium | high.
          listId     Set to move the reminder to another list.
          listTitle  Same, but by writable list name (case-insensitive exact match).
                     Mutually exclusive with listId.
          tags       Replaces all tags; [] or null clears them.
          alarms     Array of {"offsetMinutes": -180} / {"absoluteDate": "..."}; replaces all time
                     alarms, [] or null clears them. offsetMinutes needs a timed dueDate.
          location   Geofence; value replaces it, null removes it. proximity is "enter" or "leave".
        """
    )

    @Option(name: .long, help: "Reminder ID")
    public var id: String

    @OptionGroup public var input: JSONInputOptions

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureReminderAccess()
            let patch = try input.decode(ReminderUpdatePatch.self)
            let item = try ReminderService(provider: provider).update(id: id, patch: patch)
            OutputWriter.writeSuccess(item)
        }
    }
}
