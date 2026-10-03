# EventKit CLI アーキテクチャ

## 目標

- AI エージェントが安定して呼び出せる JSON-only CLI を提供する
- EventKit 固有の処理を CLI 層から分離する
- Reminders 先行、Calendar 後追いで実装しても構造が崩れないようにする
- 将来的な Skill 化や別フロントエンド追加に耐える構成にする

## パッケージ構成

```txt
Package.swift
Sources/
  EventKitCore/
    Authorization/   AuthorizationService, PermissionErrors
    Store/           EventStoreProvider
    Models/          入力型, DateParsing, Priority, DuplicateGuard
    DTO/             出力 DTO
    Services/        Reminder / ReminderList / Calendar / Event / FreeSlot service, TitleMatcher
    Serialization/   envelope, JSONCoding
    Errors/          AppError, ErrorDetails, DecodingErrorMapper
  EventKitCLI/
    CLIEntry.swift   プロセスのエントリー処理（parse / run / エラーの JSON 化）
    CommandSupport.swift
    Commands/        reminder / reminder-list / calendar / event / agenda
    Parsing/         JSON 入力の読み分け
    Output/          OutputWriter
  eventkit/
    Root.swift       @main の root command
    Info.plist       リンカで __TEXT,__info_plist に埋め込む
Tests/
  EventKitCoreTests/
  EventKitCLITests/
```

## 各ターゲットの責務

### `EventKitCore`

- `EKEventStore` の生成とライフサイクル管理
- 権限確認と権限リクエスト
- EventKit オブジェクトの検索、取得、保存、削除
- EventKit 型から CLI 向け DTO への変換
- EventKit 依存のエラーを安定したアプリ内エラーへ正規化
- Reminders / Reminder Lists / Calendars / Events / 空き時間検索のサービス実装

### `EventKitCLI`

- `swift-argument-parser` によるコマンド定義
- 引数バリデーション（`validate()` は使わず `run()` 内で行い、失敗を JSON で返す）
- `--input-json` / `--input-file` / `--input-stdin` の読み分け
- Core の戻り値を JSON envelope に包んで標準出力へ出す
- Core のエラーを終了コードへ変換する

### `eventkit`

- 実行エントリーポイントのみ
- `Root.swift` の `@main struct Root` が全サブコマンドを登録し、`static func main()` で `CLIEntry.main(Root.self)` を呼ぶ
- `Info.plist`（`CFBundleIdentifier` / `CFBundleName` / 権限の利用目的文）をリンカ設定でバイナリに埋め込む。`codesign` で署名すると Identifier が `io.github.masakichi41.eventkit` に固定される

## データフロー

```mermaid
flowchart LR
    A["CLI command"] --> B["CLIEntry (parseAsRoot)"]
    B -->|parse error| H
    B --> C["Input decoder"]
    C --> D["EventKitCore service"]
    D --> E["EKEventStore"]
    D --> F["DTO mapper"]
    F --> G["JSON envelope writer"]
    G --> H["stdout / exit code"]
```

- `CLIEntry.main` は ArgumentParser の既定の `main()` を置き換える。parse エラー（必須オプションの欠落、未知のオプション、選択肢外の値、未知のサブコマンド）は `INVALID_ARGUMENT` の envelope（exit 2）にする。`--help` / `--version` / サブコマンドの help は `CleanExit` なので、ArgumentParser のテキスト出力のまま
- 各コマンドの `run()` は `CommandSupport.run` で処理を包み、`AppError` を envelope と終了コードに変換する。サンドボックスによる XPC 遮断は `PERMISSION_DENIED`（`sandboxBlocked`）、その他の想定外のエラーは `INTERNAL_ERROR`

## 主要コンポーネント

### Authorization

- Calendar 系と Reminder 系の権限は分けて扱う
- コマンド実行時に必要な権限だけを確認する
- 権限が未決定ならリクエストする。拒否・制限・write-only・要求が通らなかった場合は `PERMISSION_DENIED` に `details.status`（`denied` / `restricted` / `writeOnly` / `notGranted` / `sandboxBlocked`）を付ける
- 文言と hint は `PermissionErrors` に集約する。権限は eventkit ではなく起動元アプリ（Terminal 等）に付与される点を hint で案内する
- サンドボックス内では権限要求前の状態が未決定に見えても実際は許可済みのことがある。要求が XPC 遮断（NSCocoaErrorDomain 4099 など）で失敗した場合は `sandboxBlocked` として扱う

### Store

- `EKEventStore` は `EventStoreProvider` が保持し、コマンドごとに 1 つ生成する
- サービスは `EventStoreProviding` をコンストラクタ注入で受け取る
- Reminder 取得の callback ベース API は `async/await` に橋渡しする

### Models / DTO

内部モデルは EventKit 型そのものを外へ出さず、CLI 契約用 DTO を返す。

- `ReminderSummaryDTO` / `ReminderDetailDTO`
- `ReminderListDTO` / `SourceDTO`
- `CalendarDTO`
- `EventSummaryDTO` / `EventDetailDTO`（`isRecurring`, `occurrenceDate` フィールド含む）
- `FreeSlotDTO`
- `AlarmDTO` / `RecurrenceRuleDTO` / `StructuredLocationDTO`（Detail に含まれる読み取り用）

入力側も JSON shape に対応する専用型を持つ。

- `ReminderCreateInput` / `ReminderCreateRequest`（単一 or `items` バッチ）
- `ReminderUpdatePatch`
- `ReminderListCreateInput`
- `EventCreateInput`
- `EventUpdatePatch`

`update` の patch は `Patchable<T>?` で「未指定（nil）」「`null`（`.setNull`）」「値（`.set`）」を区別する。

### Services

- `ReminderService`
- `ReminderListService`
- `CalendarService`
- `EventService`
- `FreeSlotService`（`event find-free-slots` の空きスロット算出）
- `TitleMatcher`（タイトルによる対象指定と、`--list-id` / `--calendar-id` フィルタの ID 検証）

各 service は次の責務だけを持つ。

- filter 条件の解釈
- EventKit オブジェクトの検索と保存
- DTO への変換
- 不正状態の検知とエラー化

CLI 由来の文字列処理や JSON 入出力は持たない。

カレンダー ID の解決は entity type ごとの `calendars(for:)` から行う（`calendar(withIdentifier:)` は reminder list と event カレンダーを区別しないため）。用途違いの ID や未知の ID は、書き込み先でもフィルタでも `NOT_FOUND` にする。

### Serialization

- 成功 / 一覧 / 削除 / エラーの envelope を統一する
- 日時は DTO 生成時に `DateParsing` でオフセット付き ISO 8601 文字列にする（`JSONEncoder` の日付戦略は使わない）
- 値が `nil` のフィールドは `null` を出さず、キーごと省略する
- キーはソートして出力する

## ID と取得戦略

- reminder / event は `calendarItemIdentifier` を公開 ID に使う
- reminder-list / calendar は `calendarIdentifier` を公開 ID に使う
- source は `sourceIdentifier` を公開 ID に使う

変更対象（更新・削除・完了するアイテム）は ID でのみ指定し、曖昧一致やタイトル一致は受け付けない。
必ず ID 解決を先に行うことで、AI 側の誤更新を防ぐ。
書き込み先のリスト / カレンダーと list フィルタだけは、タイトルの完全一致（大文字小文字無視）でも指定できる。

**ID の安定性:** `calendarItemIdentifier` / `calendarIdentifier` は iCloud 同期やアイテム移動により変わることがある。変更操作の前に `list` / `get` で ID の有効性を確認し、`NOT_FOUND` 時は再取得する設計とする。

## v1 で採る実装方針

### Reminder 先行

- 最初に `ReminderService` と `ReminderListService` を実装する
- Calendar / Event は同じ設計パターンを後から流用する
- 先に read path を固め、その DTO と error contract を mutation でも使い回す

### JSON-only

- プレーンテキスト出力は実装しない（`--help` / `--version` のみ例外）
- `--json` フラグも持たない
- 出力モードの分岐をなくし、CLI 実装とテストを軽くする

### Input の明示性

- `create` / `update` は JSON のみ
- `update` は patch 意味論を採る
- `null` と未指定を厳密に区別する。クリアできないフィールド（`title` など）への `null` は `INVALID_ARGUMENT`
- JSON の未知のキーは無視する

## テスト戦略

### `EventKitCoreTests`

- 入力型のデコードとバリデーション
- 日付パースと相対日付トークンの解決
- タイトル / ID の照合、重複判定
- エラー正規化（DecodingError の変換、権限エラーの分類）
- envelope の JSON 形式

EventKit 実体に依存する処理は、判定ロジックを純粋関数に切り出してテストする。実ストアを読むテストは、権限が無い環境では `XCTSkip` で飛ばす（権限の要求や書き込みはしない）。

### `EventKitCLITests`

- コマンド引数の受理 / 拒否
- parse エラーの `INVALID_ARGUMENT` 化と、help / version が CleanExit のまま残ること
- `--input-json` / `--input-file` / `--input-stdin` の排他と必須制約
- 埋め込み Info.plist の内容

### 手動確認

- 初回権限要求の挙動
- 実アカウント上での reminder create/update/delete
- 実カレンダー上での event create/update/delete

## 将来拡張の置き場

以下は実装しない方針（理由は `cli-spec.md` の「実装状況と対象外」を参照）。追加する場合も、新コマンドを増やすのではなく既存 `create` / `update` の JSON shape 拡張で追加する。

- reminder recurrence
- reminder の時刻アラーム
- event recurrence の書き込み

reminder geofence / tags、event structured location、free slot 検索は実装済み。
