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
    Authorization/
    Store/
    Models/
    DTO/
    Services/
    Serialization/
    Errors/
  EventKitCLI/
    Commands/
    Parsing/
    Output/
  eventkit/
    main.swift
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
- Reminders / Reminder Lists / Calendars / Events のサービス実装

### `EventKitCLI`

- `swift-argument-parser` によるコマンド定義
- 引数バリデーション
- `--input-json` / `--input-file` / `--input-stdin` の読み分け
- Core の戻り値を JSON envelope に包んで標準出力へ出す
- Core のエラーを終了コードへ変換する

### `eventkit`

- 実行エントリーポイントのみ
- `EventKitCLI` の root command を起動する

## データフロー

```mermaid
flowchart LR
    A["CLI command"] --> B["ArgumentParser"]
    B --> C["Input decoder"]
    C --> D["EventKitCore service"]
    D --> E["EKEventStore"]
    D --> F["DTO mapper"]
    F --> G["JSON envelope writer"]
    G --> H["stdout / exit code"]
```

## 主要コンポーネント

### Authorization

- Calendar 系と Reminder 系の権限は分けて扱う
- コマンド実行時に必要な権限だけを確認する
- 権限が未決定ならリクエスト、拒否なら `PERMISSION_DENIED`
- CLI 層では権限の文言を持たず、Core が状態を返す

### Store

- `EKEventStore` は Core 内の共有インスタンスとして扱う
- サービスは Store への依存をコンストラクタ注入する
- Reminder 取得の callback ベース API は `async/await` に橋渡しする

### Models / DTO

内部モデルは EventKit 型そのものを外へ出さず、CLI 契約用 DTO を返す。

- `ReminderSummaryDTO`
- `ReminderDetailDTO`
- `ReminderListDTO`
- `SourceDTO`
- `CalendarDTO`
- `EventSummaryDTO`（`isRecurring`, `occurrenceDate` フィールド含む）
- `EventDetailDTO`（`isRecurring`, `occurrenceDate` フィールド含む）

入力側も JSON shape に対応する専用型を持つ。

- `ReminderCreateInput`
- `ReminderUpdatePatch`
- `ReminderListCreateInput`
- `EventCreateInput`
- `EventUpdatePatch`

### Services

- `ReminderService`
- `ReminderListService`
- `CalendarService`
- `EventService`

各 service は次の責務だけを持つ。

- filter 条件の解釈
- EventKit オブジェクトの検索と保存
- DTO への変換
- 不正状態の検知とエラー化

CLI 由来の文字列処理や JSON 入出力は持たない。

### Serialization

- 成功 / 一覧 / 削除 / エラーの envelope を統一する
- `JSONEncoder` の日付戦略は ISO 8601 固定
- `null` は省略せず出す

## ID と取得戦略

- reminder / event は `calendarItemIdentifier` を公開 ID に使う
- reminder-list / calendar は `calendarIdentifier` を公開 ID に使う
- source は `sourceIdentifier` を公開 ID に使う

変更系は曖昧一致やタイトル一致を受け付けない。
必ず ID 解決を先に行うことで、AI 側の誤更新を防ぐ。

**ID の安定性:** `calendarItemIdentifier` / `calendarIdentifier` は iCloud 同期やアイテム移動により変わることがある。変更操作の前に `list` / `get` で ID の有効性を確認し、`NOT_FOUND` 時は再取得する設計とする。

## v1 で採る実装方針

### Reminder 先行

- 最初に `ReminderService` と `ReminderListService` を実装する
- Calendar / Event は同じ設計パターンを後から流用する
- 先に read path を固め、その DTO と error contract を mutation でも使い回す

### JSON-only

- プレーンテキスト出力は実装しない
- `--json` フラグも持たない
- 出力モードの分岐をなくし、CLI 実装とテストを軽くする

### Input の明示性

- `create` / `update` は JSON のみ
- `update` は patch 意味論を採る
- `null` と未指定を厳密に区別する

## テスト戦略

### `EventKitCoreTests`

- 入力型のバリデーション
- filter から predicate への変換
- DTO 変換
- エラー正規化
- JSON 日付形式

EventKit 実体への依存を減らすため、Store アクセスは protocol で抽象化する。

### `EventKitCLITests`

- コマンド引数の受理 / 拒否
- `--input-json` / `--input-file` / `--input-stdin` の排他と必須制約
- envelope 形式の固定
- 終了コードの変換

### 手動確認

- 初回権限要求の挙動
- 実アカウント上での reminder create/update/delete
- 実カレンダー上での event create/update/delete

## 将来拡張の置き場

以下は v1 では後回しにするが、既存設計へ追加しやすいように入力 DTO と service に拡張ポイントを残す。

- reminder recurrence
- reminder alarms
- reminder geofence
- reminder tags
- event recurrence
- event structured location
- free slot 検索

これらは新コマンドを増やすのではなく、既存 `create` / `update` の JSON shape 拡張で追加する。
