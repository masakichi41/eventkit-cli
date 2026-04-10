# EventKit CLI 詳細アーキテクチャ設計

## 概要

このドキュメントは `docs/architecture.md` で定義した方針を、ファイル単位の責務・型定義・依存関係・ビルド設定まで具体化したものである。

## Package.swift 構成

```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "eventkit-cli",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "eventkit", targets: ["eventkit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
    ],
    targets: [
        // ── Core ライブラリ ──
        .target(
            name: "EventKitCore",
            dependencies: [],
            linkerSettings: [
                .linkedFramework("EventKit"),
            ]
        ),
        // ── CLI 層 ──
        .target(
            name: "EventKitCLI",
            dependencies: [
                "EventKitCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        // ── 実行エントリーポイント ──
        .executableTarget(
            name: "eventkit",
            dependencies: ["EventKitCLI"],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Sources/eventkit/Info.plist",
                ]),
            ]
        ),
        // ── テスト ──
        .testTarget(
            name: "EventKitCoreTests",
            dependencies: ["EventKitCore"]
        ),
        .testTarget(
            name: "EventKitCLITests",
            dependencies: ["EventKitCLI"]
        ),
    ]
)
```

### Info.plist

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>EventKit CLI needs access to your calendars.</string>
    <key>NSRemindersFullAccessUsageDescription</key>
    <string>EventKit CLI needs access to your reminders.</string>
</dict>
</plist>
```

配置先: `Sources/eventkit/Info.plist`

linkerSettings の `-sectcreate` で実行バイナリの `__TEXT` セグメントに埋め込む。これにより macOS の TCC が usage description を認識し、権限ダイアログを表示できる。

## ファイル構成と各ファイルの責務

```txt
Sources/
  EventKitCore/
    Errors/
      AppError.swift              # アプリ統一エラー型
    Authorization/
      AuthorizationService.swift  # EKEventStore の権限確認・リクエスト
    Store/
      EventStoreProvider.swift    # EKEventStore のラッパー protocol + 実装
    DTO/
      ReminderDTO.swift           # ReminderSummaryDTO, ReminderDetailDTO
      ReminderListDTO.swift       # ReminderListDTO, SourceDTO
      CalendarDTO.swift           # CalendarDTO
      EventDTO.swift              # EventSummaryDTO, EventDetailDTO
    Models/
      ReminderInput.swift         # ReminderCreateInput, ReminderUpdatePatch
      EventInput.swift            # EventCreateInput, EventUpdatePatch
      Priority.swift              # Priority enum (none/low/medium/high)
      DateParsing.swift           # ISO 8601 / date-only パース
    Services/
      ReminderService.swift       # Reminder の CRUD
      ReminderListService.swift   # ReminderList の取得
      CalendarService.swift       # Calendar の取得
      EventService.swift          # Event の CRUD
    Serialization/
      Envelope.swift              # 成功/一覧/削除/エラーの JSON envelope
      JSONCoding.swift            # JSONEncoder/JSONDecoder の共通設定

  EventKitCLI/
    Root.swift                    # @main の root command 定義
    Commands/
      Reminder/
        ReminderGroup.swift       # `eventkit reminder` サブコマンドグループ
        ReminderList.swift        # `eventkit reminder list`
        ReminderGet.swift         # `eventkit reminder get`
        ReminderCreate.swift      # `eventkit reminder create`
        ReminderUpdate.swift      # `eventkit reminder update`
        ReminderComplete.swift    # `eventkit reminder complete`
        ReminderDelete.swift      # `eventkit reminder delete`
      ReminderList/
        ReminderListGroup.swift   # `eventkit reminder-list` サブコマンドグループ
        ReminderListList.swift    # `eventkit reminder-list list`
      Calendar/
        CalendarGroup.swift       # `eventkit calendar` サブコマンドグループ
        CalendarList.swift        # `eventkit calendar list`
      Event/
        EventGroup.swift          # `eventkit event` サブコマンドグループ
        EventList.swift           # `eventkit event list`
        EventGet.swift            # `eventkit event get`
        EventCreate.swift         # `eventkit event create`
        EventUpdate.swift         # `eventkit event update`
        EventDelete.swift         # `eventkit event delete`
    Parsing/
      JSONInputSource.swift       # --input-json / --input-file / --input-stdin の排他読み分け
    Output/
      OutputWriter.swift          # Envelope → stdout JSON 書き出し + exit code 変換

  eventkit/
    main.swift                    # EventKitCLI.Root.main() を呼ぶだけ
    Info.plist                    # TCC 用 usage description
```

## 主要な型定義

### エラー型 (`AppError.swift`)

```swift
enum AppError: Error {
    case invalidArgument(message: String)
    case jsonInputInvalid(message: String)
    case permissionDenied(message: String)
    case notFound(message: String)
    case sourceNotWritable(message: String)
    case dateRangeInvalid(message: String)
    case saveFailed(message: String)
    case unsupportedFeature(message: String)
    case internalError(message: String)

    /// CLI 仕様のエラーコード文字列
    var code: String { ... }

    /// CLI 仕様の終了コード
    var exitCode: Int32 { ... }
}
```

### EventStore 抽象化 (`EventStoreProvider.swift`)

テスト時に実際の EventKit に依存しないよう protocol で抽象化する。

```swift
import EventKit

protocol EventStoreProviding {
    var store: EKEventStore { get }

    func requestReminderAccess() async throws
    func requestCalendarAccess() async throws
}

final class EventStoreProvider: EventStoreProviding {
    let store = EKEventStore()

    func requestReminderAccess() async throws {
        let granted = try await store.requestFullAccessToReminders()
        guard granted else { throw AppError.permissionDenied(message: "Reminder access denied") }
    }

    func requestCalendarAccess() async throws {
        let granted = try await store.requestFullAccessToEvents()
        guard granted else { throw AppError.permissionDenied(message: "Calendar access denied") }
    }
}
```

### 権限確認 (`AuthorizationService.swift`)

```swift
struct AuthorizationService {
    let provider: EventStoreProviding

    /// Reminder 系コマンドの前に呼ぶ
    func ensureReminderAccess() async throws {
        let status = EKEventStore.authorizationStatus(for: .reminder)
        switch status {
        case .fullAccess:
            return
        case .notDetermined:
            try await provider.requestReminderAccess()
        default:
            throw AppError.permissionDenied(message: "Reminder access denied. Grant access in System Settings > Privacy & Security > Reminders.")
        }
    }

    /// Calendar/Event 系コマンドの前に呼ぶ
    func ensureCalendarAccess() async throws {
        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .fullAccess:
            return
        case .notDetermined:
            try await provider.requestCalendarAccess()
        default:
            throw AppError.permissionDenied(message: "Calendar access denied. Grant access in System Settings > Privacy & Security > Calendars.")
        }
    }
}
```

### DTO 型

DTO は `Codable` に準拠し、JSON encoder/decoder で直接変換する。

```swift
// ── Reminder ──
struct ReminderSummaryDTO: Codable {
    let id: String
    let title: String
    let status: String          // "open" | "completed"
    let priority: String        // "none" | "low" | "medium" | "high"
    let dueDate: String?        // ISO 8601 or YYYY-MM-DD or null
    let completedAt: String?    // ISO 8601 or null
    let list: ListRef

    struct ListRef: Codable {
        let id: String
        let title: String
    }
}

struct ReminderDetailDTO: Codable {
    let id: String
    let title: String
    let status: String
    let priority: String
    let dueDate: String?
    let hasDueTime: Bool
    let completedAt: String?
    let notes: String?
    let url: String?
    let list: ReminderSummaryDTO.ListRef
}

// ── Event ──
struct EventSummaryDTO: Codable {
    let id: String
    let occurrenceDate: String  // ISO 8601 or YYYY-MM-DD
    let title: String
    let allDay: Bool
    let isRecurring: Bool
    let start: String           // ISO 8601 or YYYY-MM-DD
    let end: String
    let location: String?
    let calendar: CalendarRef

    struct CalendarRef: Codable {
        let id: String
        let title: String
    }
}

struct EventDetailDTO: Codable {
    let id: String
    let occurrenceDate: String
    let title: String
    let allDay: Bool
    let isRecurring: Bool
    let start: String
    let end: String
    let location: String?
    let notes: String?
    let url: String?
    let calendar: EventSummaryDTO.CalendarRef
}
```

DTO のフィールド `dueDate` / `start` / `end` / `occurrenceDate` は手動で文字列フォーマットする（`JSONEncoder.dateEncodingStrategy` ではなく独自変換）。理由: 日付のみ (`YYYY-MM-DD`) と日時 (`ISO 8601`) を場面に応じて使い分ける必要があるため。

### 入力型

```swift
// ── Reminder Input ──
struct ReminderCreateInput: Decodable {
    let title: String
    let listId: String
    let dueDate: String?        // ISO 8601 or YYYY-MM-DD
    let notes: String?
    let priority: String?       // "none" | "low" | "medium" | "high"
    let url: String?
}

/// null と未指定を区別するための Patch 型
struct ReminderUpdatePatch: Decodable {
    let title: Patchable<String>?
    let dueDate: Patchable<String>?
    let notes: Patchable<String>?
    let priority: Patchable<String>?
    let url: Patchable<String>?
    let listId: Patchable<String>?
}

// ── Event Input ──
struct EventCreateInput: Decodable {
    let title: String
    let calendarId: String
    let start: String           // ISO 8601 or YYYY-MM-DD
    let end: String
    let location: String?
    let notes: String?
    let url: String?
}

struct EventUpdatePatch: Decodable {
    let title: Patchable<String>?
    let start: Patchable<String>?
    let end: Patchable<String>?
    let location: Patchable<String>?
    let notes: Patchable<String>?
    let url: Patchable<String>?
    let calendarId: Patchable<String>?
}
```

### Patchable 型（null と未指定の区別）

`update` の JSON で「フィールドが存在しない（変更しない）」と「フィールドが `null`（クリアする）」を区別するための wrapper。

```swift
/// JSON の `null` と未指定を区別する型
enum Patchable<T: Codable>: Codable {
    case set(T)     // 値が指定された
    case setNull    // null が指定された（= クリア）
    // 未指定の場合は Optional 側で nil になる

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .setNull
        } else {
            self = .set(try container.decode(T.self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .set(let value):
            try container.encode(value)
        case .setNull:
            try container.encodeNil()
        }
    }
}
```

使い方: `ReminderUpdatePatch` の各フィールドは `Patchable<String>?`。
- フィールドが JSON にない → `nil`（変更しない）
- フィールドが `null` → `.setNull`（クリア）
- フィールドに値あり → `.set("value")`（更新）

### Envelope (`Envelope.swift`)

```swift
struct SuccessEnvelope<T: Encodable>: Encodable {
    let ok = true
    let item: T
}

struct ListEnvelope<T: Encodable>: Encodable {
    let ok = true
    let items: [T]
    let count: Int
    let hasMore: Bool?   // reminder list / calendar list では nil（出力しない）
}

struct DeleteEnvelope: Encodable {
    let ok = true
    let deletedId: String
}

struct ErrorEnvelope: Encodable {
    let ok = false
    let error: ErrorDetail

    struct ErrorDetail: Encodable {
        let code: String
        let message: String
    }
}
```

`hasMore` を `nil` にすると `encodeIfPresent` で JSON から省略される。`ListEnvelope` は `reminder-list list` / `calendar list` で `hasMore: nil` とし、`reminder list` / `event list` では `hasMore: true/false` を入れる。

### JSON 入力の読み分け (`JSONInputSource.swift`)

```swift
import ArgumentParser
import Foundation

/// --input-json / --input-file / --input-stdin の排他グループ
struct JSONInputOptions: ParsableArguments {
    @Option(help: "Inline JSON string")
    var inputJson: String?

    @Option(help: "Path to JSON file", transform: { URL(fileURLWithPath: $0) })
    var inputFile: URL?

    @Flag(help: "Read JSON from stdin")
    var inputStdin: Bool = false

    /// 排他バリデーション後に JSON Data を返す
    func readJSON() throws -> Data {
        let sources = [inputJson != nil, inputFile != nil, inputStdin].filter { $0 }
        guard sources.count == 1 else {
            throw AppError.invalidArgument(
                message: "Exactly one of --input-json, --input-file, or --input-stdin is required"
            )
        }

        if let json = inputJson {
            guard let data = json.data(using: .utf8) else {
                throw AppError.jsonInputInvalid(message: "Invalid UTF-8 in --input-json")
            }
            return data
        }

        if let file = inputFile {
            do {
                return try Data(contentsOf: file)
            } catch {
                throw AppError.jsonInputInvalid(message: "Cannot read file: \(file.path)")
            }
        }

        // inputStdin
        return FileHandle.standardInput.readDataToEndOfFile()
    }

    /// JSON Data をデコードして返す
    func decode<T: Decodable>(_ type: T.Type) throws -> T {
        let data = try readJSON()
        do {
            return try JSONCoding.decoder.decode(type, from: data)
        } catch {
            throw AppError.jsonInputInvalid(message: "JSON decode error: \(error.localizedDescription)")
        }
    }
}
```

### JSON 共通設定 (`JSONCoding.swift`)

```swift
import Foundation

enum JSONCoding {
    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        // 日付は DTO 内で手動文字列化するため dateEncodingStrategy は不要
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        return d
    }()
}
```

`sortedKeys` にする理由: AI が JSON を読むとき、キー順が安定していると差分比較やパターン認識が容易になる。

### OutputWriter (`OutputWriter.swift`)

```swift
import Foundation

enum OutputWriter {
    static func writeSuccess<T: Encodable>(_ item: T) {
        write(SuccessEnvelope(item: item))
    }

    static func writeList<T: Encodable>(_ items: [T], count: Int, hasMore: Bool? = nil) {
        write(ListEnvelope(items: items, count: count, hasMore: hasMore))
    }

    static func writeDeleted(_ id: String) {
        write(DeleteEnvelope(deletedId: id))
    }

    static func writeError(_ error: AppError) {
        write(ErrorEnvelope(error: .init(code: error.code, message: error.message)))
    }

    private static func write<T: Encodable>(_ value: T) {
        let data = try! JSONCoding.encoder.encode(value)
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write("\n".data(using: .utf8)!)
    }
}
```

### Service 層の例 (`ReminderService.swift`)

```swift
import EventKit

struct ReminderService {
    let provider: EventStoreProviding

    private var store: EKEventStore { provider.store }

    func list(
        listIds: [String],
        status: String,
        query: String?,
        priorities: [String],
        dueStart: Date?,
        dueEnd: Date?,
        limit: Int,
        offset: Int
    ) async throws -> (items: [ReminderSummaryDTO], count: Int) {
        // 1. 対象カレンダーを解決
        let calendars: [EKCalendar]?
        if !listIds.isEmpty {
            calendars = listIds.compactMap { store.calendar(withIdentifier: $0) }
        } else {
            calendars = nil
        }

        // 2. predicate を構築
        let predicate: NSPredicate
        switch status {
        case "completed":
            predicate = store.predicateForCompletedReminders(
                withCompletionDateStarting: nil, ending: nil, calendars: calendars)
        case "all":
            // open + completed の両方を取得するため、2 回フェッチして結合
            // （簡略化のため incomplete を取得）
            predicate = store.predicateForIncompleteReminders(
                withDueDateStarting: nil, ending: nil, calendars: calendars)
        default: // "open"
            predicate = store.predicateForIncompleteReminders(
                withDueDateStarting: nil, ending: nil, calendars: calendars)
        }

        // 3. fetchReminders (callback → async 橋渡し)
        let reminders = try await withCheckedThrowingContinuation { cont in
            store.fetchReminders(matching: predicate) { result in
                if let result {
                    cont.resume(returning: result)
                } else {
                    cont.resume(throwing: AppError.internalError(message: "Failed to fetch reminders"))
                }
            }
        }

        // 4. アプリ側フィルタ（query, priority, dueStart/dueEnd）
        var filtered = reminders
        // ... フィルタ処理 ...

        // 5. ソート（dueDate 昇順、due なしは末尾）
        filtered.sort { ... }

        // 6. ページネーション
        let count = filtered.count
        let page = Array(filtered.dropFirst(offset).prefix(limit))

        // 7. DTO 変換
        let items = page.map { ReminderSummaryDTO(from: $0) }
        return (items: items, count: count)
    }

    // get, create, update, complete, delete も同様の構造
}
```

### コマンド定義の例 (`ReminderList.swift`)

```swift
import ArgumentParser
import EventKitCore

struct ReminderListCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "List reminders"
    )

    @Option(name: .long, help: "Filter by reminder list ID (repeatable)")
    var listId: [String] = []

    @Option(name: .long, help: "Filter by status: open, completed, all")
    var status: String = "open"

    @Option(name: .long, help: "Search in title, notes, URL")
    var query: String?

    @Option(name: .long, help: "Filter by priority (repeatable): none, low, medium, high")
    var priority: [String] = []

    @Option(name: .long, help: "Due date range start (ISO 8601)")
    var dueStart: String?

    @Option(name: .long, help: "Due date range end (ISO 8601)")
    var dueEnd: String?

    @Option(name: .long, help: "Maximum number of items to return")
    var limit: Int = 10

    @Option(name: .long, help: "Number of items to skip")
    var offset: Int = 0

    mutating func run() async {
        do {
            let provider = EventStoreProvider()
            let auth = AuthorizationService(provider: provider)
            try await auth.ensureReminderAccess()

            let service = ReminderService(provider: provider)
            let (items, count) = try await service.list(
                listIds: listId,
                status: status,
                query: query,
                priorities: priority,
                dueStart: /* parse */,
                dueEnd: /* parse */,
                limit: limit,
                offset: offset
            )

            let hasMore = offset + items.count < count
            OutputWriter.writeList(items, count: count, hasMore: hasMore)
        } catch let error as AppError {
            OutputWriter.writeError(error)
            Foundation.exit(error.exitCode)
        } catch {
            let appError = AppError.internalError(message: error.localizedDescription)
            OutputWriter.writeError(appError)
            Foundation.exit(appError.exitCode)
        }
    }
}
```

### Root コマンド (`Root.swift`)

```swift
import ArgumentParser

@main
struct Root: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "eventkit",
        abstract: "EventKit CLI for AI agents",
        subcommands: [
            ReminderGroup.self,
            ReminderListGroup.self,
            CalendarGroup.self,
            EventGroup.self,
        ]
    )
}
```

### サブコマンドグループの例 (`ReminderGroup.swift`)

```swift
import ArgumentParser

struct ReminderGroup: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "reminder",
        abstract: "Manage reminders",
        subcommands: [
            ReminderListCommand.self,
            ReminderGetCommand.self,
            ReminderCreateCommand.self,
            ReminderUpdateCommand.self,
            ReminderCompleteCommand.self,
            ReminderDeleteCommand.self,
        ]
    )
}
```

### エントリーポイント (`main.swift`)

```swift
// @main は Root.swift にあるため、このファイルの名前は
// "main.swift" ではなく "Entrypoint.swift" 等にリネームする必要がある。
// もしくは main.swift を使い、Root から @main を外す。
```

**方針:** `@main` を `Root` に付ける場合、`eventkit` ターゲット内に `main.swift` を置くことはできない（Swift コンパイラが二重エントリーポイントエラーを出す）。`Root` は `EventKitCLI` ターゲットに属するため、`eventkit` ターゲットには `Entrypoint.swift` として以下を置く:

```swift
// Sources/eventkit/Entrypoint.swift
// エントリーポイントは EventKitCLI.Root の @main で処理される。
// このファイルは eventkit ターゲットが空にならないための placeholder。
```

ただし、SwiftPM の `executableTarget` は `@main` 属性のある型を依存先のモジュールからインポートしても自動的にエントリーポイントとして認識しない。そのため以下の 2 パターンのどちらかを選ぶ:

**パターン A（推奨）: `Root` を `eventkit` ターゲットに置く**

`Root` 定義を `Sources/eventkit/Root.swift` に移動する。`@main` はこのファイルに付く。`EventKitCLI` は `Root` を含まず、各サブコマンドとユーティリティだけを提供する。

**パターン B: `main.swift` で明示起動**

`Root` から `@main` を外し、`Sources/eventkit/main.swift` で `Root.main()` を呼ぶ:

```swift
import EventKitCLI
Root.main()
```

→ **パターン A** を採用する。理由: `@main` による起動は swift-argument-parser の推奨パターンであり、`AsyncParsableCommand` の `async` ランタイムセットアップも自動で行われる。

## 依存関係図

```
eventkit (executable)
  ├── Root.swift (@main, imports EventKitCLI)
  └── Info.plist

EventKitCLI (library)
  ├── Commands/*
  ├── Parsing/JSONInputSource.swift
  ├── Output/OutputWriter.swift
  ├── depends on: EventKitCore
  └── depends on: swift-argument-parser

EventKitCore (library)
  ├── Authorization/
  ├── Store/
  ├── Models/
  ├── DTO/
  ├── Services/
  ├── Serialization/
  ├── Errors/
  └── depends on: EventKit.framework (system)
```

## コード署名

TCC 権限（カレンダー・リマインダーへのアクセス）を得るには、バイナリに署名が必要。開発時は ad-hoc 署名で十分:

```bash
swift build
codesign -s - -f --entitlements /dev/null .build/debug/eventkit
```

配布時は Developer ID で署名する。Homebrew formula を作る場合はそこで署名ステップを入れる。

## エラーハンドリングフロー

```
コマンド実行
  → 権限チェック（ensureXxxAccess）
    → 失敗: AppError.permissionDenied → OutputWriter.writeError → exit(3)
  → サービス呼び出し
    → 失敗: AppError.xxx → OutputWriter.writeError → exit(対応コード)
  → 成功: OutputWriter.writeSuccess/writeList/writeDeleted → exit(0)
  → 予期しないエラー: AppError.internalError にラップ → exit(1)
```

全コマンドで同じ `do-catch` パターンを使う。共通のエラーハンドリングラッパーを用意してもよいが、Step 1 時点ではコマンドごとに書き、重複が気になった段階で抽出する。
