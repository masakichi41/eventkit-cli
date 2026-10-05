# EventKit CLI 詳細アーキテクチャ設計

## 概要

このドキュメントは `docs/architecture.md` で定義した方針を、ファイル単位の責務・型定義・依存関係・ビルド設定まで具体化したものである。コード例は実装からの抜粋で、細部は省略している。正確な挙動はソースと `docs/cli-spec.md` を正とする。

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
            linkerSettings: [
                .linkedFramework("EventKit"),
                .linkedFramework("CoreLocation"),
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
            exclude: ["Info.plist"],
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
        .testTarget(name: "EventKitCoreTests", dependencies: ["EventKitCore"]),
        .testTarget(name: "EventKitCLITests", dependencies: ["EventKitCLI"]),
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
    <key>CFBundleIdentifier</key>
    <string>io.github.masakichi41.eventkit</string>
    <key>CFBundleName</key>
    <string>eventkit</string>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>EventKit CLI needs access to your calendars.</string>
    <key>NSRemindersFullAccessUsageDescription</key>
    <string>EventKit CLI needs access to your reminders.</string>
</dict>
</plist>
```

配置先: `Sources/eventkit/Info.plist`

linkerSettings の `-sectcreate` で実行バイナリの `__TEXT,__info_plist` セクションに埋め込む。これにより macOS の TCC が usage description を認識し、権限ダイアログを表示できる。`codesign` で署名すると埋め込み plist が bind され、`codesign -dv` の Identifier が `CFBundleIdentifier`（`io.github.masakichi41.eventkit`）に固定される。リンカの ad-hoc 署名だけのバイナリ（`swift build -c release` 直後）は plist を bind しないため、Identifier は `eventkit` のままになる。

## ファイル構成と各ファイルの責務

```txt
Sources/
  EventKitCore/
    Errors/
      AppError.swift              # アプリ統一エラー型（code / exitCode / hint）
      ErrorDetails.swift          # error.details（文字列 or 文字列配列の map）
      DecodingErrorMapper.swift   # DecodingError → JSON_INPUT_INVALID（details.field 付き）
    Authorization/
      AuthorizationService.swift  # 権限状態の確認・リクエスト
      PermissionErrors.swift      # PERMISSION_DENIED の status / hint、サンドボックス遮断の検出
    Store/
      EventStoreProvider.swift    # EKEventStore のラッパー protocol + 実装
    DTO/
      ReminderDTO.swift           # ReminderSummaryDTO, ReminderDetailDTO
      ReminderListDTO.swift       # ReminderListDTO, SourceDTO, ReminderListListResponse
      CalendarDTO.swift           # CalendarDTO
      EventDTO.swift              # EventSummaryDTO, EventDetailDTO
      FreeSlotDTO.swift           # find-free-slots の 1 スロット
      AlarmDTO.swift              # AlarmDTO（読み取り）と AlarmInput（相対 / 絶対アラームの入力）
      RecurrenceRuleDTO.swift / StructuredLocationDTO.swift
    Models/
      ReminderInput.swift         # ReminderCreateInput, ReminderCreateRequest, ReminderUpdatePatch, Patchable
      EventInput.swift            # EventCreateInput, EventUpdatePatch
      ReminderListInput.swift     # ReminderListCreateInput
      LocationInput.swift         # StructuredLocationInput
      Priority.swift              # Priority enum (none/low/medium/high)
      DateParsing.swift           # ISO 8601 / date-only / 相対日付トークンのパース
      DuplicateGuard.swift        # --if-duplicate の DuplicatePolicy と重複判定
      Collections.swift           # deduplicatedPreservingOrder
    Services/
      ReminderService.swift       # Reminder の CRUD / complete / agenda 用の取得
      ReminderListService.swift   # ReminderList の list / get / create / delete
      CalendarService.swift       # Calendar の list / get
      EventService.swift          # Event の CRUD
      FreeSlotService.swift       # 空きスロットの算出
      TitleMatcher.swift          # タイトル照合と ID フィルタの検証（候補つき NOT_FOUND）
      ServiceSupport.swift        # URL パース、EKStructuredLocation 生成、entity type 別のカレンダー解決
      AlarmHelpers.swift / TagHelper.swift
    Serialization/
      Envelope.swift              # 成功/一覧/削除/エラー/agenda の JSON envelope
      JSONCoding.swift            # JSONEncoder/JSONDecoder の共通設定

  EventKitCLI/
    CLIEntry.swift                # parse / run とエラーの JSON 化（Root.main から呼ぶ）
    CommandSupport.swift          # run() 共通のエラー処理、引数検証、resolvedRange
    Commands/
      Reminder/                   # reminder list / get / create / update / complete / uncomplete / delete
      ReminderList/               # reminder-list list / get / create / delete
      Calendar/                   # calendar list / get
      Event/                      # event list / get / create / update / delete / find-free-slots
      Agenda/                     # agenda
    Parsing/
      JSONInputSource.swift       # --input-json / --input-file / --input-stdin の排他読み分け
      DuplicatePolicy+Argument.swift
    Output/
      OutputWriter.swift          # Envelope → stdout JSON 書き出し

  eventkit/
    Root.swift                    # @main の root command（サブコマンド登録 + main()）
    Info.plist                    # TCC 用 usage description と bundle identity
```

## 主要な型定義

### エラー型 (`AppError.swift`)

```swift
public enum AppError: Error, Equatable {
    case invalidArgument(message: String, details: ErrorDetails? = nil, hint: String? = nil)
    case jsonInputInvalid(message: String, details: ErrorDetails? = nil, hint: String? = nil)
    case permissionDenied(message: String, details: ErrorDetails? = nil, hint: String? = nil)
    case notFound(message: String, details: ErrorDetails? = nil, hint: String? = nil)
    case alreadyExists(message: String, details: ErrorDetails? = nil, hint: String? = nil)
    case sourceNotWritable(message: String, details: ErrorDetails? = nil, hint: String? = nil)
    case dateRangeInvalid(message: String, details: ErrorDetails? = nil, hint: String? = nil)
    case saveFailed(message: String, details: ErrorDetails? = nil, hint: String? = nil)
    case ioFailed(message: String, details: ErrorDetails? = nil, hint: String? = nil)
    case unsupportedFeature(message: String, details: ErrorDetails? = nil, hint: String? = nil)  // 予約。現状未使用
    case internalError(message: String, details: ErrorDetails? = nil, hint: String? = nil)

    public var code: String { ... }        // "INVALID_ARGUMENT" など
    public var exitCode: Int32 { ... }     // 2 / 3 / 4 / 5 / 6 / 7 / 1
    public var hint: String? { ... }       // 呼び出し側の hint、無ければコードごとの既定値（無いコードもある）
}
```

### EventStore 抽象化 (`EventStoreProvider.swift`)

```swift
public protocol EventStoreProviding {
    var store: EKEventStore { get }
    func requestReminderAccess() async throws
    func requestCalendarAccess() async throws
}

public final class EventStoreProvider: EventStoreProviding {
    public let store: EKEventStore

    public func requestReminderAccess() async throws {
        let granted = try await requestAccess(entityType: .reminder)  // macOS 14+: requestFullAccessToReminders
        guard granted else {
            throw PermissionErrors.error(.notGranted, entity: .reminders)
        }
    }
    // requestCalendarAccess も同様
}
```

### 権限確認 (`AuthorizationService.swift` / `PermissionErrors.swift`)

```swift
public struct AuthorizationService {
    public func ensureReminderAccess() async throws {
        try await ensureAccess(
            status: EKEventStore.authorizationStatus(for: .reminder),
            entity: .reminders,
            request: provider.requestReminderAccess
        )
    }

    private func ensureAccess(status:entity:request:) async throws {
        if let failure = Self.failureStatus(for: status) {        // denied / restricted / writeOnly
            throw PermissionErrors.error(failure, entity: entity)
        }
        guard status == .notDetermined else { return }
        do {
            try await request()                                   // false なら notGranted
        } catch let error as AppError {
            throw error
        } catch where PermissionErrors.isSandboxBlocked(error) {  // NSCocoaErrorDomain 4099 等
            throw PermissionErrors.sandboxBlocked()
        }
    }
}
```

`PermissionErrors.error(_:entity:)` は `details.status` と状態ごとの hint を持つ `PERMISSION_DENIED` を作る。`isSandboxBlocked` は NSError の code / description と underlying error を見て、XPC 遮断（`Mach error 4099`、`com.apple.CalendarAgent` / `com.apple.remindd` への lookup 失敗）を判定する。

### DTO 型

DTO は `Codable` に準拠し、synthesized の `encode(to:)` で JSON にする。`nil` のプロパティは `encodeIfPresent` によりキーごと省略される。

```swift
public struct ReminderSummaryDTO: Codable, Equatable {
    public let id: String
    public let title: String
    public let status: String          // "open" | "completed"
    public let priority: String        // "none" | "low" | "medium" | "high"
    public let dueDate: String?        // ISO 8601 or YYYY-MM-DD（無ければ省略）
    public let completedAt: String?    // ISO 8601（無ければ省略）
    public let list: ListRef
}

public struct ReminderDetailDTO: Codable, Equatable {
    // Summary の項目に加えて
    public let hasDueTime: Bool
    public let notes: String?
    public let tags: [String]
    public let url: String?
    public let recurrenceRules: [RecurrenceRuleDTO]?
    public let alarms: [AlarmDTO]?
    public let location: StructuredLocationDTO?
}

public struct EventSummaryDTO: Codable, Equatable {
    public let id: String
    public let occurrenceDate: String  // ISO 8601 or YYYY-MM-DD
    public let title: String
    public let allDay: Bool
    public let isRecurring: Bool
    public let start: String
    public let end: String
    public let location: String?
    public let calendar: CalendarRef
}
// EventDetailDTO は notes / url / alarms / recurrenceRules / structuredLocation を追加で持つ
```

DTO のフィールド `dueDate` / `start` / `end` / `occurrenceDate` は `DateParsing` で手動で文字列化する（`JSONEncoder.dateEncodingStrategy` ではなく独自変換）。理由: 日付のみ (`YYYY-MM-DD`) と日時 (`ISO 8601`) を場面に応じて使い分ける必要があるため。

### 入力型

```swift
public struct ReminderCreateInput: Decodable {
    public let title: String
    public let listId: String?          // listId / listTitle はどちらか一方が必須
    public let listTitle: String?
    public let dueDate: String?         // ISO 8601 / YYYY-MM-DD / 相対トークン
    public let notes: String?
    public let priority: String?        // 値の検証は Priority(validating:)（INVALID_ARGUMENT）
    public let url: String?
    public let tags: [String]?
    public let location: StructuredLocationInput?
    public let alarms: [AlarmInput]?     // offsetMinutes は時刻付き dueDate が必要（ReminderService で検証）
}

/// 単一 or {"items": [...]} のバッチ
public enum ReminderCreateRequest: Decodable {
    case single(ReminderCreateInput)
    case batch([ReminderCreateInput])
}

public struct ReminderUpdatePatch: Decodable {
    public let title: Patchable<String>?
    public let dueDate: Patchable<String>?
    public let notes: Patchable<String>?
    public let priority: Patchable<String>?
    public let url: Patchable<String>?
    public let listId: Patchable<String>?
    public let listTitle: Patchable<String>?
    public let tags: Patchable<[String]>?
    public let location: Patchable<StructuredLocationInput>?
    public let alarms: Patchable<[AlarmInput]>?
}

public struct EventCreateInput: Decodable {
    public let title: String
    public let calendarId: String?      // calendarId / calendarTitle はどちらか一方が必須
    public let calendarTitle: String?
    public let start: String            // ISO 8601 / YYYY-MM-DD / 相対トークン
    public let end: String
    public let location: String?
    public let structuredLocation: StructuredLocationInput?
    public let notes: String?
    public let url: String?
    public let alarms: [AlarmInput]?
}
// EventUpdatePatch は各フィールドを Patchable で持つ
```

Decodable の synthesized 実装なので、JSON の未知のキーは無視される。

### Patchable 型（null と未指定の区別）

```swift
public enum Patchable<T: Decodable>: Decodable {
    case set(T)     // 値が指定された
    case setNull    // null が指定された（= クリア）
    // 未指定の場合は Optional 側で nil になる

    /// クリアできないフィールド（title など）への null を INVALID_ARGUMENT にする
    public static func rejectNull(_ patch: Patchable<T>?, field: String) throws
}
```

patch 型は `decodePatchableIfPresent` で「キーが無ければ nil」「`null` なら `.setNull`」「値なら `.set`」にデコードする。

### Envelope (`Envelope.swift`)

```swift
public struct SuccessEnvelope<T: Encodable>: Encodable {
    public let ok = true
    public let item: T
    public let warning: Warning?   // 重複ガードの DUPLICATE_SUSPECTED。nil なら省略
    public let skipped: Bool?      // --if-duplicate skip で作成しなかった場合のみ true
}

public struct ListEnvelope<T: Encodable>: Encodable {
    public let ok = true
    public let items: [T]
    public let count: Int
    public let hasMore: Bool?              // reminder list / event list のみ
    public let resolvedRange: ResolvedRange?  // 相対トークン使用時のみ
}

public struct DeleteEnvelope<Item: Encodable>: Encodable {
    public let ok = true
    public let deletedId: String
    public let deletedItem: Item?
}

public struct ErrorEnvelope: Encodable {
    public let ok = false
    public let error: ErrorDetail   // code / message / hint? / details?
}
```

### JSON 入力の読み分け (`JSONInputSource.swift`)

```swift
public struct JSONInputOptions: ParsableArguments {
    @Option(name: .long, help: "Inline JSON string") public var inputJson: String?
    @Option(name: .long, help: "Path to JSON file") public var inputFile: String?
    @Flag(name: .long, help: "Read JSON from stdin") public var inputStdin = false

    public func readJSON() throws -> Data {
        // 3 つのうち 1 つだけ → それ以外は INVALID_ARGUMENT
        // --input-file を読めない → IO_FAILED（details.path）
    }

    public func decode<T: Decodable>(_ type: T.Type) throws -> T {
        let data = try readJSON()
        do {
            return try JSONCoding.decoder.decode(type, from: data)
        } catch {
            throw DecodingErrorMapper.appError(from: error)   // JSON_INPUT_INVALID + details.field
        }
    }
}
```

### JSON 共通設定 (`JSONCoding.swift`)

```swift
public enum JSONCoding {
    public static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }()
    public static let decoder = JSONDecoder()
}
```

`sortedKeys` にする理由: AI が JSON を読むとき、キー順が安定していると差分比較やパターン認識が容易になる。

### エントリー処理 (`CLIEntry.swift`)

```swift
public enum CLIEntry {
    public static func main(_ root: any AsyncParsableCommand.Type, arguments: [String]? = nil) async {
        do {
            var command = try root.parseAsRoot(arguments)
            if var asyncCommand = command as? AsyncParsableCommand {
                try await asyncCommand.run()
            } else {
                try command.run()   // ArgumentParser の HelpCommand など
            }
        } catch {
            guard let appError = appError(for: error, root: root) else {
                root.exit(withError: error)   // CleanExit: --help / --version はテキストのまま
            }
            OutputWriter.writeError(appError)
            Foundation.exit(appError.exitCode)
        }
    }

    /// AppError はそのまま。CleanExit は nil。それ以外の parse エラーは
    /// INVALID_ARGUMENT（message = ArgumentParser のメッセージ、details.option / details.argument）
    public static func appError(for error: Error, root: any ParsableCommand.Type) -> AppError?
}
```

### コマンド共通処理 (`CommandSupport.swift`)

```swift
enum CommandSupport {
    static func run(_ operation: () async throws -> Void) async {
        do {
            try await operation()
        } catch let error as AppError {
            OutputWriter.writeError(error)
            Foundation.exit(error.exitCode)
        } catch where PermissionErrors.isSandboxBlocked(error) {
            // EventKit 呼び出しがサンドボックスの XPC 遮断で失敗した
            let wrapped = PermissionErrors.sandboxBlocked()
            OutputWriter.writeError(wrapped)
            Foundation.exit(wrapped.exitCode)
        } catch {
            let wrapped = AppError.internalError(message: error.localizedDescription)
            OutputWriter.writeError(wrapped)
            Foundation.exit(wrapped.exitCode)
        }
    }

    static func validatePagination(limit: Int, offset: Int) throws   // 負値は INVALID_ARGUMENT
    static func requireIds(_ ids: [String]) throws                   // complete / uncomplete の --id 必須
}
```

ArgumentParser の `validate()` で投げたエラーは parse エラー扱いになり、AppError の code / details を失う。そのため引数の検証は `run()` 内（`CommandSupport.run` のクロージャ）で行う。

### Service 層の例 (`ReminderService.list`)

```swift
public func list(
    listIds: [String], status: String, query: String?, priorities: [String], tags: [String],
    dueStart: Date?, dueEnd: Date?, limit: Int, offset: Int
) async throws -> (items: [ReminderSummaryDTO], count: Int) {
    // 1. --list-id を reminder 用カレンダーから解決（未知・用途違いの ID は NOT_FOUND）
    let calendars = try store.calendars(matchingIdentifiers: listIds, for: .reminder)
    // 2. status / priority を検証し、open / completed / all を fetch（callback → async 橋渡し）
    let reminders = try await fetchReminders(status: normalizedStatus, calendars: calendars)
    // 3. アプリ側フィルタ（query / priority / due 範囲 [start, end) / tags）とソート
    // 4. ページネーションと DTO 変換
}
```

`store.calendars(matchingIdentifiers:for:)`（`ServiceSupport.swift`）は `calendars(for: entityType)` から ID を探し、見つからない ID があれば `TitleMatcher.matchIds` が `NOT_FOUND`（`details.missingIds` と候補）を投げる。書き込み先の `listId` / `calendarId` も同じく `calendar(withIdentifier:for:)` で entity type を確認する。

### コマンド定義の例 (`ReminderList.swift`)

```swift
public struct ReminderListCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(commandName: "list", abstract: "List reminders")

    @Option(name: .long, help: "Filter by reminder list ID (repeatable)")
    public var listId: [String] = []

    // 日付系オプションは `--due-start -7d` のように負の相対トークンを空白区切りで渡せるよう unconditional
    @Option(name: .long, parsing: .unconditional, help: "Due date range start: ...")
    public var dueStart: String?

    @Option(name: .long, parsing: .unconditional, help: "Due date range end, exclusive: ...")
    public var dueEnd: String?

    @Option(name: .long, help: "Maximum number of items to return")
    public var limit = 10
    // ...

    public mutating func run() async {
        await CommandSupport.run {
            try CommandSupport.validatePagination(limit: limit, offset: offset)
            let provider = EventStoreProvider()
            try await AuthorizationService(provider: provider).ensureReminderAccess()
            let parsedDueStart = try dueStart.map { try DateParsing.parseDateTimeAllowingRelative($0, fieldName: "dueStart") }
            // ...
            let result = try await service.list(...)
            OutputWriter.writeList(result.items, count: result.count, hasMore: hasMore, resolvedRange: resolvedRange)
        }
    }
}
```

### Root コマンド (`Sources/eventkit/Root.swift`)

```swift
import ArgumentParser
import EventKitCLI

@main
struct Root: AsyncParsableCommand {
    static let version = "0.1.0"

    static let configuration = CommandConfiguration(
        commandName: "eventkit",
        abstract: "EventKit CLI for AI agents",
        version: version,
        subcommands: [
            ReminderGroup.self,
            ReminderListGroup.self,
            CalendarGroup.self,
            EventGroup.self,
            AgendaCommand.self,
        ]
    )

    static func main() async {
        await CLIEntry.main(Root.self)
    }
}
```

`@main` を付けた `Root` は `eventkit` ターゲットに置く（`main.swift` は無い）。SwiftPM の `executableTarget` は依存モジュール側の `@main` をエントリーポイントとして認識しないため。`static func main()` を定義して ArgumentParser の既定の main を置き換え、parse エラーも JSON で返す。

## 依存関係図

```
eventkit (executable)
  ├── Root.swift (@main, imports EventKitCLI)
  └── Info.plist（リンカで埋め込み）

EventKitCLI (library)
  ├── CLIEntry.swift / CommandSupport.swift
  ├── Commands/*
  ├── Parsing/*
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
  └── depends on: EventKit.framework / CoreLocation.framework (system)
```

## コード署名

TCC 権限（カレンダー・リマインダーへのアクセス）は、eventkit を起動したアプリ（Terminal / iTerm2 / Ghostty など）に対して付与される。バイナリ自体の署名は、TCC がバイナリを識別するために使われる。開発時は ad-hoc 署名で十分:

```bash
swift build
codesign -s - -f .build/debug/eventkit
codesign -dv .build/debug/eventkit   # Identifier=io.github.masakichi41.eventkit
```

配布時は release workflow で Developer ID 署名する（`codesign --force --options runtime --timestamp --sign "Developer ID Application" ...`）。署名時に埋め込み plist が bind されるので、Identifier は `io.github.masakichi41.eventkit` で安定する。

## エラーハンドリングフロー

```
CLIEntry.main
  → parseAsRoot
    → parse エラー: INVALID_ARGUMENT（details.option / argument）→ exit(2)
    → --help / --version: テキスト出力 → exit(0)
  → command.run() → CommandSupport.run { ... }
    → 引数検証（limit / offset / --id）: INVALID_ARGUMENT → exit(2)
    → 権限チェック（ensureXxxAccess）
      → 失敗: PERMISSION_DENIED（details.status）→ exit(3)
    → JSON 入力の読み込み・デコード
      → 失敗: INVALID_ARGUMENT / JSON_INPUT_INVALID → exit(2)、IO_FAILED → exit(5)
    → サービス呼び出し
      → 失敗: AppError.xxx → OutputWriter.writeError → exit(対応コード)
    → 成功: OutputWriter.writeSuccess / writeList / writeDeleted / writeRaw → exit(0)
    → サンドボックスの XPC 遮断: PERMISSION_DENIED（sandboxBlocked）→ exit(3)
    → 予期しないエラー: INTERNAL_ERROR にラップ → exit(1)
```
