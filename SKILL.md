# EventKit CLI

- name: `eventkit-cli`
- description: `macOS の EventKit を使って Apple Reminders と Apple Calendar を JSON-only で操作する CLI。ID 解決後に reminder/event の取得・作成・更新・削除を行うときに使う。`
- metadata:
  - os: `darwin`
  - requires:
    - `eventkit`

## いつ使うか

- Apple Reminders の一覧取得、詳細取得、作成、更新、完了、未完了戻し、削除を行うとき
- Reminder list の一覧取得、詳細取得、作成、削除を行うとき
- Calendar の一覧取得、詳細取得を行うとき
- Apple Calendar のイベント一覧取得、詳細取得、作成、更新、削除を行うとき

## 使わないとき

- 人間向けの整形テキスト出力が必要なとき
- タイトル曖昧一致のまま更新や削除をしたいとき
- イベントの recurrence の作成・変更が必要なとき（読み取りは可能）
- リマインダーの繰り返しルールの作成・変更が必要なとき（非対応）
- リマインダーの時刻ベースのアラーム（「30分前」等）が必要なとき（EventKit 側の挙動が不安定で非対応、位置ベースのリマインダーのみ対応）
- リマインダーのタグを Apple Reminders アプリの「本物のタグ」と連動させたいとき（本 CLI のタグは `notes` 内の `#xxx` 形式で疑似的に実装しているため、アプリ側の専用 UI とは連動しない）

## 基本原則

- 出力は常に JSON
- 変更系は必ず ID 指定
- `create` / `update` は `--input-json` / `--input-file` / `--input-stdin` のいずれか 1 つを必須とする
- `reminder list` の既定 `status` は `open`
- `event list` は `--start` と `--end` が必須
- 繰り返しイベントの `get` / `update` / `delete` は `id` に加えて `occurrenceDate` を指定する
- 繰り返しイベントの `update` / `delete` で `--span future` を指定すると以降のオカレンスも変更（デフォルト: `this`）
- `event create` / `event update` では `alarms` で通知を設定できる（例: `[{"offsetMinutes":-15}]` = 15分前通知）
- `event create` / `event update` では `structuredLocation` で地図表示用の緯度経度付き場所を設定できる
- `reminder create` / `reminder update` では `tags` で `#xxx` 形式のタグを設定できる（`notes` 末尾に埋め込まれる）
- `reminder create` / `reminder update` では `location` で位置ベースのリマインダー（geofence）を設定できる。`proximity` は `"enter"` か `"leave"`
- `reminder list --tag <tag>` でタグフィルタが可能（複数指定で AND マッチ）
- `reminder get` / `event get` の出力に `recurrenceRules`、`alarms`、`structuredLocation`（イベントのみ）が含まれる（読み取り専用、書き込み不可のものは対象外）

## 推奨フロー

### Reminder

1. `eventkit reminder-list list --writable-only`
2. `eventkit reminder list --list-id <LIST_ID> --limit 10`
3. 必要なら `eventkit reminder get --id <REMINDER_ID>`
4. 変更時は `eventkit reminder update --id <REMINDER_ID> --input-json '<json>'`
5. 完了は `eventkit reminder complete --id <REMINDER_ID>`、戻しは `eventkit reminder uncomplete --id <REMINDER_ID>`

### Reminder List

1. `eventkit reminder-list list --writable-only --include-sources`
2. 詳細取得: `eventkit reminder-list get --id <LIST_ID>`
3. 作成: `eventkit reminder-list create --input-json '{"title":"新リスト"}'`
4. 削除: `eventkit reminder-list delete --id <LIST_ID>`

### Calendar

1. `eventkit calendar list --writable-only`
2. 詳細取得: `eventkit calendar get --id <CALENDAR_ID>`

### Event

1. `eventkit calendar list --writable-only`
2. `eventkit event list --start <ISO8601> --end <ISO8601> --calendar-id <CALENDAR_ID>`
3. 必要なら `eventkit event get --id <EVENT_ID> --occurrence-date <OCCURRENCE_DATE>`
4. 変更時は `eventkit event update --id <EVENT_ID> --occurrence-date <OCCURRENCE_DATE> --input-json '<json>'`
5. 空き時間検索: `eventkit event find-free-slots --start <ISO8601> --end <ISO8601> [--min-duration <minutes>]`

## 代表例

```bash
eventkit reminder create --input-json '{"title":"牛乳を買う","listId":"LIST_ID","priority":"medium"}'
```

```bash
eventkit reminder uncomplete --id REMINDER_ID
```

```bash
eventkit reminder-list create --input-json '{"title":"買い物リスト"}'
```

```bash
eventkit calendar get --id CALENDAR_ID
```

```bash
eventkit event list --start 2026-04-08T00:00:00+09:00 --end 2026-04-09T00:00:00+09:00 --limit 10
```

```bash
eventkit event create --input-json '{"title":"会議","calendarId":"CAL_ID","start":"2026-04-10T14:00:00+09:00","end":"2026-04-10T15:00:00+09:00","alarms":[{"offsetMinutes":-15}]}'
```

```bash
eventkit reminder create --input-json '{"title":"買い物","listId":"LIST_ID","tags":["shopping","home"]}'
```

```bash
eventkit reminder list --tag shopping --limit 20
```

```bash
eventkit reminder create --input-json '{"title":"帰宅時にゴミ出し","listId":"LIST_ID","location":{"title":"自宅","latitude":35.6895,"longitude":139.6917,"radius":100,"proximity":"enter"}}'
```

```bash
eventkit event create --input-json '{"title":"対面会議","calendarId":"CAL_ID","start":"2026-04-10T14:00:00+09:00","end":"2026-04-10T15:00:00+09:00","structuredLocation":{"title":"渋谷オフィス","latitude":35.6595,"longitude":139.7005}}'
```

## エラー時の扱い

- `PERMISSION_DENIED`: システム設定の Calendars / Reminders 権限を案内する
- `NOT_FOUND`: ID が失効した可能性がある。`list` / `get` で再取得する
- `INVALID_ARGUMENT`: 日時のオフセット漏れ、必須項目不足、フォーマット混在を見直す
- `JSON_INPUT_INVALID`: JSON 構文または shape を修正する
- `SOURCE_NOT_WRITABLE`: `--writable-only` 付きの list / calendar から選び直す
- `SAVE_FAILED`: 一時失敗の可能性があるため再試行し、それでも失敗するならユーザーに報告する
