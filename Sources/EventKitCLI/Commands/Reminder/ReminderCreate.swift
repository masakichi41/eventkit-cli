import ArgumentParser
import EventKitCore

public struct ReminderCreateCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "create",
        abstract: "Create one or more reminders",
        discussion: """
        Pass the reminder body as JSON via one of --input-json / --input-file / --input-stdin.

        Required fields: title, plus exactly one of listId / listTitle.
        listTitle matches a writable list by name (case-insensitive exact match);
        unknown or ambiguous titles fail with candidate ids in error.details.

        Minimal JSON (no discovery round-trip needed):
          {"title": "Buy milk", "listTitle": "Shopping"}

        Batch JSON (1-50 items, nothing is created unless all validate):
          {"items": [
            {"title": "Eggs", "listTitle": "Shopping"},
            {"title": "Milk", "listTitle": "Shopping"}
          ]}
        A single object returns {"ok":true,"item":{...}}; an items array returns
        {"ok":true,"items":[...],"count":N}. If any item is invalid, nothing is
        created and the error names the offending items[N].

        Full JSON with optional fields:
          {
            "title": "Buy milk",
            "listId": "LIST_ID",
            "dueDate": "2026-05-09T14:00:00+09:00",
            "priority": "medium",
            "notes": "From the shop near the station",
            "url": "https://example.com",
            "tags": ["shopping", "home"],
            "alarms": [{"offsetMinutes": -1440}, {"absoluteDate": "2026-05-08T21:00:00+09:00"}],
            "location": {
              "title": "Supermarket",
              "latitude": 35.6895,
              "longitude": 139.6917,
              "radius": 100,
              "proximity": "enter"
            }
          }

        Field notes:
          dueDate    ISO datetime with offset (timed), "YYYY-MM-DD" (date-only), or a
                     relative token: today | tomorrow | yesterday | +Nd (date-only result).
          priority   One of: none | low | medium | high.
          tags       Stored as #tag tokens appended to notes (not Apple's native tags).
          alarms     {"offsetMinutes": -180} = 3 h before dueDate (needs a timed dueDate), or
                     {"absoluteDate": "<ISO datetime with offset>"} = at that instant.
          location   Location-based (geofence) reminder. proximity is "enter" or "leave".

        With --dedupe-key KEY, a duplicate is an open reminder in any list whose notes
        contain KEY as a token (title and dueDate are ignored), and KEY is appended to
        the new reminder's notes. Combine with --if-duplicate skip for idempotent imports.
        """
    )

    @Option(
        name: .long,
        help: "What to do when a duplicate (same title + due date) open reminder exists in the list: warn (create anyway, add a warning; default) | skip (return the existing reminder, create nothing)"
    )
    public var ifDuplicate: DuplicatePolicy = .warn

    @Option(
        name: .long,
        help: "Source key such as src:portal-12345 (no whitespace or '#'). Duplicates are then matched by this key in notes, in any list, instead of title + due date. The key is added to the new reminder's notes."
    )
    public var dedupeKey: String?

    @OptionGroup public var input: JSONInputOptions

    public init() {}

    public mutating func run() async {
        await CommandSupport.run {
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureReminderAccess()
            let service = ReminderService(provider: provider)

            // Branch on the request shape: a top-level `items` array triggers the
            // batch path and the `{"ok":true,"items":[...],"count":N}` response;
            // a single object keeps the legacy `{"ok":true,"item":{...}}` shape.
            switch try input.decode(ReminderCreateRequest.self) {
            case .single(let item):
                let result = try await service.create(input: item, ifDuplicate: ifDuplicate, dedupeKey: dedupeKey)
                OutputWriter.writeSuccess(
                    result.item,
                    warning: result.warning,
                    skipped: result.skipped ? true : nil
                )
            case .batch(let inputs):
                guard dedupeKey == nil else {
                    throw AppError.invalidArgument(
                        message: "--dedupe-key is not supported with batch items",
                        hint: "Create items one at a time to use --dedupe-key."
                    )
                }
                guard ifDuplicate != .skip else {
                    throw AppError.invalidArgument(
                        message: "--if-duplicate skip is not supported with batch items",
                        hint: "Create items one at a time to use skip, or drop --if-duplicate for the batch."
                    )
                }
                let items = try service.create(inputs: inputs)
                OutputWriter.writeList(items, count: items.count)
            }
        }
    }
}
