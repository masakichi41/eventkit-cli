# EventKit CLI 仕様

## 目的

この CLI は人間の対話操作ではなく、AI エージェントから安定して呼び出されることを最優先に設計する。
そのため、出力は JSON のみ、変更系は ID 指定前提、`create` / `update` は JSON 入力前提とする。

## 設計原則

- トップレベルの資源は `reminder` / `reminder-list` / `calendar` / `event` の 4 つに限定する
- 出力は常に JSON object を返す
- `create` / `update` は JSON のみ受け付ける
- 変更系コマンドは必ず単一 ID を受け取る
- `list` は検索機能を統合し、複数条件の filter を受け付ける
- 日時は入力・出力ともに ISO 8601 固定とする
- 対話プロンプトは一切出さない

## リソース ID 方針

| 資源 | CLI 上の `id` | EventKit 側の識別子 |
|------|---------------|---------------------|
| reminder | reminder ID | `calendarItemIdentifier` |
| event | event ID | `calendarItemIdentifier`（繰り返しイベントではシリーズ共通。オカレンス特定には `occurrenceDate` を併用） |
| reminder-list | reminder list ID | `calendarIdentifier` |
| calendar | calendar ID | `calendarIdentifier` |
| source | source ID | `sourceIdentifier` |

AI は原則として次の流れで利用する。

1. `list` で候補と ID を取得する
2. 対象の `id` を確定する
3. `get` または変更系コマンドを呼ぶ

**ID の安定性に関する注意:**
`calendarItemIdentifier` / `calendarIdentifier` は iCloud 同期やアイテムの移動により変わることがある。変更操作の前に `list` / `get` で ID の有効性を確認すること。`NOT_FOUND` が返った場合は ID が失効した可能性があるため、`list` で再取得する。

## グローバル仕様

### 出力 envelope

成功時:

```json
{
  "ok": true,
  "item": {}
}
```

一覧成功時:

```json
{
  "ok": true,
  "items": [],
  "count": 0,
  "hasMore": false
}
```

- `count`: フィルタ条件に合致する総件数（`limit` / `offset` 適用前）
- `hasMore`: `offset + items.length < count` のとき `true`

`hasMore` は `--limit` / `--offset` をサポートするコマンド（`reminder list`, `event list`）のみ含む。`reminder-list list` / `calendar list` は全件返却のため `hasMore` を含まない。

削除成功時:

```json
{
  "ok": true,
  "deletedId": "..."
}
```

失敗時:

```json
{
  "ok": false,
  "error": {
    "code": "NOT_FOUND",
    "message": "Reminder was not found",
    "details": {}
  }
}
```

### 終了コード

| 終了コード | 意味 |
|-----------|------|
| 0 | 成功 |
| 2 | 引数または JSON 入力が不正 |
| 3 | 権限不足または権限拒否 |
| 4 | 対象が存在しない |
| 5 | 保存失敗 |
| 6 | 未対応機能または実行不可 |
| 1 | その他の内部エラー |

### 共通エラーコード

- `INVALID_ARGUMENT`
- `JSON_INPUT_INVALID`
- `PERMISSION_DENIED`
- `NOT_FOUND` — ID が失効した可能性がある場合、`list` で再取得を推奨
- `SOURCE_NOT_WRITABLE`
- `DATE_RANGE_INVALID`
- `SAVE_FAILED`
- `UNSUPPORTED_FEATURE`
- `INTERNAL_ERROR`

### 日時の扱い

- 入力: ISO 8601 でオフセット付き必須（例: `2026-04-07T18:00:00+09:00`）。オフセットなしは `INVALID_ARGUMENT`
- 出力: システムのローカルタイムゾーンにオフセット付きで返す
- オフセット付き ISO 8601 は**絶対時刻**を表す。`get` の出力をそのまま `update` の入力に使っても時刻は変わらない
- 日付のみ形式 (`YYYY-MM-DD`) は以下の場合に使用する:
  - 終日イベントの `start` / `end`
  - 終日イベントの `--occurrence-date`
  - リマインダーの `dueDate`（時刻なし期限。EventKit の `dueDateComponents` に年月日のみセット）
- `timeZone`（IANA 名）フィールドは v1 では含めない。recurrence サポート時に追加予定

### JSON 入力の渡し方

`create` / `update` は次のいずれか一つで JSON を受け取る。

- `--input-json '<json>'`
- `--input-file /path/to/input.json`
- `--input-stdin`（stdin から読む）

3 つのうちいずれか 1 つを必須とする。複数指定、または未指定の場合は `INVALID_ARGUMENT` とする。

### 値の更新ルール

- `update` で未指定のフィールドは変更しない
- `update` で `null` を渡したフィールドは値をクリアする
- `update` で配列を渡したフィールドは全置換する
- 完了状態の変更は専用コマンドで扱い、`update` では扱わない

## コマンド一覧

```txt
eventkit reminder list
eventkit reminder get
eventkit reminder create
eventkit reminder update
eventkit reminder complete
eventkit reminder delete

eventkit reminder-list list

eventkit calendar list

eventkit event list
eventkit event get
eventkit event create
eventkit event update
eventkit event delete
```

現時点では以下は未実装とし、MVP 後に同じ契約方針で追加する。

```txt
eventkit reminder uncomplete
eventkit reminder-list get
eventkit reminder-list create
eventkit reminder-list delete
eventkit calendar get
```

`calendar find-free-slots` は将来拡張とし、MVP には含めない。

## Reminder

### `eventkit reminder list`

用途:
リマインダーの一覧取得と検索。

主な引数:

- `--list-id <id>`: 対象 list を絞る。複数指定可
- `--status <open|completed|all>`: デフォルトは `open`
- `--query <text>`: タイトル、メモ、URL を対象に大文字小文字区別なしの部分一致検索（OR）
- `--priority <none|low|medium|high>`: 複数指定可
- `--due-start <iso8601>`: due なしのリマインダーは除外される。日付のみ `dueDate` は当日 `00:00:00`（システムローカル TZ）として比較
- `--due-end <iso8601>`: due なしのリマインダーは除外される。日付のみ `dueDate` は当日 `00:00:00`（システムローカル TZ）として比較
- `--limit <n>`: デフォルト 10
- `--offset <n>`: デフォルト 0

ソート順: `dueDate` 昇順。due なしのリマインダーは末尾。

返却:

```json
{
  "ok": true,
  "items": [
    {
      "id": "REMINDER_ID",
      "title": "牛乳を買う",
      "status": "open",
      "priority": "medium",
      "dueDate": "2026-04-07T18:00:00+09:00",
      "completedAt": null,
      "list": {
        "id": "LIST_ID",
        "title": "Inbox"
      }
    }
  ],
  "count": 1,
  "hasMore": false
}
```

`status` のデフォルトを `open` にする理由は、AI 利用時の大半が未完了タスクの探索であり、完了済みを省くことでノイズとトークン消費を抑えられるため。

### `eventkit reminder get`

主な引数:

- `--id <id>`

返却:

```json
{
  "ok": true,
  "item": {
    "id": "REMINDER_ID",
    "title": "牛乳を買う",
    "status": "open",
    "priority": "medium",
    "dueDate": "2026-04-07T18:00:00+09:00",
    "hasDueTime": true,
    "completedAt": null,
    "notes": "駅前の店で買う",
    "url": null,
    "list": {
      "id": "LIST_ID",
      "title": "Inbox"
    }
  }
}
```

### `eventkit reminder create`

主な引数:

- `--input-json '<json>'` または `--input-file <path>` または `--input-stdin`

入力 JSON:

```json
{
  "title": "牛乳を買う",
  "listId": "LIST_ID",
  "dueDate": "2026-04-07T18:00:00+09:00",
  "notes": "駅前の店で買う",
  "priority": "medium",
  "url": "https://example.com"
}
```

日付のみ期限の入力 JSON:

```json
{
  "title": "レポートを提出する",
  "listId": "LIST_ID",
  "dueDate": "2026-04-07",
  "priority": "high"
}
```

`dueDate` が `YYYY-MM-DD` の場合は時刻なし期限として扱う。`YYYY-MM-DDTHH:MM:SS±HH:MM` の場合は時刻付き期限。

必須:

- `title`
- `listId`

返却:

成功時は変更後の DetailDTO を `{"ok": true, "item": {...}}` 形式で返す。

### `eventkit reminder update`

主な引数:

- `--id <id>`
- `--input-json '<json>'` または `--input-file <path>` または `--input-stdin`

入力 JSON:

```json
{
  "title": "牛乳と卵を買う",
  "dueDate": null,
  "notes": "ドラッグストアでも可",
  "priority": "high",
  "url": null,
  "listId": "NEW_LIST_ID"
}
```

返却:

成功時は変更後の DetailDTO を `{"ok": true, "item": {...}}` 形式で返す。

### `eventkit reminder complete`

主な引数:

- `--id <id>`

返却:

成功時は変更後の DetailDTO を `{"ok": true, "item": {...}}` 形式で返す。

### `eventkit reminder delete`

主な引数:

- `--id <id>`

## Reminder List

### `eventkit reminder-list list`

用途:
リマインダー list 一覧の取得。後続の `create` に必要な source 情報の発見もここに統合する。

主な引数:

- `--include-sources`: 利用可能な source 一覧も返す
- `--writable-only`: 書き込み可能な list のみ返す

返却:

```json
{
  "ok": true,
  "items": [
    {
      "id": "LIST_ID",
      "title": "Inbox",
      "isWritable": true,
      "source": {
        "id": "SOURCE_ID",
        "title": "iCloud",
        "type": "caldav"
      }
    }
  ],
  "sources": [
    {
      "id": "SOURCE_ID",
      "title": "iCloud",
      "type": "caldav",
      "isWritable": true
    }
  ],
  "count": 1
}
```

`--include-sources` を省略した場合、`sources` は返さない。

## Calendar

### `eventkit calendar list`

主な引数:

- `--writable-only`

返却:

```json
{
  "ok": true,
  "items": [
    {
      "id": "CALENDAR_ID",
      "title": "Personal",
      "color": "#ff3b30",
      "isWritable": true,
      "source": {
        "id": "SOURCE_ID",
        "title": "iCloud",
        "type": "caldav"
      }
    }
  ],
  "count": 1
}
```

## Event

### `eventkit event list`

用途:
指定期間内のイベント一覧取得。全件取得はサポートしない。

主な引数:

- `--start <iso8601>`: 必須
- `--end <iso8601>`: 必須
- `--calendar-id <id>`: 複数指定可
- `--query <text>`: タイトル、メモ、場所を対象に大文字小文字区別なしの部分一致検索（OR）
- `--limit <n>`: デフォルト 10
- `--offset <n>`: デフォルト 0

ソート順: `start` 昇順。

`--start` / `--end` を必須にする理由は、AI が誤って巨大な期間を取得してトークンを消費するのを防ぐため。

返却:

```json
{
  "ok": true,
  "items": [
    {
      "id": "EVENT_ID_1",
      "occurrenceDate": "2026-04-08T10:00:00+09:00",
      "title": "Weekly Sync",
      "allDay": false,
      "isRecurring": true,
      "start": "2026-04-08T10:00:00+09:00",
      "end": "2026-04-08T10:30:00+09:00",
      "location": "Meeting Room A",
      "calendar": {
        "id": "CALENDAR_ID",
        "title": "Personal"
      }
    },
    {
      "id": "EVENT_ID_2",
      "occurrenceDate": "2026-04-08",
      "title": "Holiday",
      "allDay": true,
      "isRecurring": false,
      "start": "2026-04-08",
      "end": "2026-04-08",
      "location": null,
      "calendar": {
        "id": "CALENDAR_ID",
        "title": "Personal"
      }
    }
  ],
  "count": 2,
  "hasMore": false
}
```

### `eventkit event get`

主な引数:

- `--id <id>`
- `--occurrence-date <iso8601>`: 繰り返しイベントの特定オカレンスを指定。繰り返しイベントでは必須

返却（時間指定・繰り返しイベント）:

```json
{
  "ok": true,
  "item": {
    "id": "EVENT_ID",
    "occurrenceDate": "2026-04-08T10:00:00+09:00",
    "title": "Weekly Sync",
    "allDay": false,
    "isRecurring": true,
    "start": "2026-04-08T10:00:00+09:00",
    "end": "2026-04-08T10:30:00+09:00",
    "location": "Meeting Room A",
    "notes": "Agenda in Notion",
    "url": "https://example.com",
    "calendar": {
      "id": "CALENDAR_ID",
      "title": "Personal"
    }
  }
}
```

返却（終日イベント）:

```json
{
  "ok": true,
  "item": {
    "id": "EVENT_ID",
    "occurrenceDate": "2026-04-08",
    "title": "Holiday",
    "allDay": true,
    "isRecurring": false,
    "start": "2026-04-08",
    "end": "2026-04-08",
    "location": null,
    "notes": null,
    "url": null,
    "calendar": {
      "id": "CALENDAR_ID",
      "title": "Personal"
    }
  }
}
```

- `allDay` は読み取り専用フィールド。入力では `start` / `end` の形式で判定する。
- `isRecurring` は読み取り専用フィールド。繰り返しイベントかどうかを示す。
- `occurrenceDate` は読み取り専用フィールド。そのオカレンスの開始日時。繰り返しイベントでは `id` + `occurrenceDate` の組でオカレンスを一意に特定する。非繰り返しイベントでは `start` と同値。
- `--occurrence-date` は非繰り返しイベントに渡しても受理される（無視される）。AI は `list` の出力から `id` + `occurrenceDate` を常にセットで渡すパターンに統一してよい。

### `eventkit event create`

主な引数:

- `--input-json '<json>'` または `--input-file <path>` または `--input-stdin`

時間指定イベントの入力 JSON:

```json
{
  "title": "Weekly Sync",
  "calendarId": "CALENDAR_ID",
  "start": "2026-04-08T10:00:00+09:00",
  "end": "2026-04-08T10:30:00+09:00",
  "location": "Meeting Room A",
  "notes": "Agenda in Notion",
  "url": "https://example.com"
}
```

終日イベントの入力 JSON:

```json
{
  "title": "Holiday",
  "calendarId": "CALENDAR_ID",
  "start": "2026-04-08",
  "end": "2026-04-08"
}
```

`start` / `end` の形式で終日かどうかを判定する:

- 日付のみ (`YYYY-MM-DD`) → 終日イベント
- datetime + offset (`YYYY-MM-DDTHH:MM:SS±HH:MM`) → 時間指定イベント
- 終日イベントの `end` は inclusive（単日イベントは `start` と `end` が同じ日付）
- `start` と `end` は同じ形式でなければならない（混在はエラー）

必須:

- `title`
- `calendarId`
- `start`
- `end`

返却:

成功時は変更後の DetailDTO を `{"ok": true, "item": {...}}` 形式で返す。

### `eventkit event update`

主な引数:

- `--id <id>`
- `--occurrence-date <iso8601>`: 繰り返しイベントの特定オカレンスを指定。繰り返しイベントでは必須
- `--input-json '<json>'` または `--input-file <path>` または `--input-stdin`

入力 JSON:

```json
{
  "title": "Weekly Sync (moved)",
  "start": "2026-04-08T11:00:00+09:00",
  "end": "2026-04-08T11:30:00+09:00",
  "location": null,
  "notes": "Updated agenda"
}
```

繰り返しイベントの場合、指定オカレンスのみ変更する（EventKit の `.thisEvent` span）。全オカレンスや以降の変更は post-MVP で `--span this|future` フラグとして追加予定。

返却:

成功時は変更後の DetailDTO を `{"ok": true, "item": {...}}` 形式で返す。

### `eventkit event delete`

主な引数:

- `--id <id>`
- `--occurrence-date <iso8601>`: 繰り返しイベントの特定オカレンスを指定。繰り返しイベントでは必須

繰り返しイベントの場合、`--occurrence-date` で指定したオカレンスのみ削除する（EventKit の `.thisEvent` span）。

## MVP 範囲と後続拡張

MVP に含める:

- reminder の基本 CRUD
- reminder-list の list
- calendar の list
- event の list / get / create / update / delete

MVP 後に追加する基本コマンド:

- reminder の uncomplete
- reminder-list の get / create / delete
- calendar の get

MVP 後の拡張機能:

- reminder の recurrence
- reminder の alarms
- reminder の geofence / structured location
- reminder の tags
- event の recurrence（`--span this|future` フラグ、`timeZone` フィールド含む）
- event の structured location
- free slot 検索

後続追加でも既存の resource 階層と JSON 契約は変えない。
拡張機能は、新しいフィールドを JSON 入力に追加しても既存コマンド名は変えない。

## 付録

### Priority マッピング

CLI の priority 値と EventKit 内部値の対応:

| CLI 値 | EventKit 内部値 | 備考 |
|--------|-----------------|------|
| `none` | 0 | 優先度なし |
| `low` | 9 | Apple Reminders の「低」 |
| `medium` | 5 | Apple Reminders の「中」 |
| `high` | 1 | Apple Reminders の「高」 |
