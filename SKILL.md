# EventKit CLI

- name: `eventkit-cli`
- description: `macOS の EventKit を使って Apple Reminders と Apple Calendar を JSON-only で操作する CLI。reminder/event の取得・作成・更新・削除、agenda 取得、空き時間検索を行うときに使う。`
- metadata:
  - os: `darwin`
  - requires:
    - `eventkit`

## いつ使うか

- Apple Reminders の一覧取得、詳細取得、作成(単発/一括)、更新、完了、未完了戻し、削除を行うとき
- Reminder list の一覧取得、詳細取得、作成、削除を行うとき
- Calendar の一覧取得、詳細取得を行うとき
- Apple Calendar のイベント一覧取得、詳細取得、作成、更新、削除、空き時間検索を行うとき
- 「今日の予定とタスク」をまとめて取得するとき(`agenda`)

## 使わないとき

- 人間向けの整形テキスト出力が必要なとき
- イベントの recurrence の作成・変更が必要なとき(読み取りは可能)
- リマインダーの繰り返しルールの作成・変更が必要なとき(非対応)
- リマインダーの時刻ベースのアラーム(「30分前」等)が必要なとき(EventKit 側の挙動が不安定で非対応、位置ベースのリマインダーのみ対応)
- リマインダーのタグを Apple Reminders アプリの「本物のタグ」と連動させたいとき(本 CLI のタグは `notes` 内の `#xxx` 形式で疑似的に実装しているため、アプリ側の専用 UI とは連動しない)

## 基本原則

- 出力は常に JSON。エラーには `hint`(復旧手順)と `details`(`field` / `candidateIds` / `candidateTitles` / `missingIds` 等)が付くので、まずそれを読んで自己修正する
- 日時は ISO 8601 + オフセット、または相対トークン `today` / `tomorrow` / `yesterday` / `+Nd` / `+Nh`。相対トークンを使った list 系応答には `resolvedRange` が付く
- 追加先は `listId` / `calendarId`(ID 直指定)または `listTitle` / `calendarTitle`(書き込み可能対象の名前を大文字小文字無視で完全一致)。同時指定は不可。名前が見つからない/曖昧なときは `details.candidateIds` / `candidateTitles` に候補が返る
- 変更系(update / complete / delete)は必ず ID 指定
- `create` / `update` は `--input-json` / `--input-file` / `--input-stdin` のいずれか 1 つを必須とする
- `reminder create` は `{"items": [...]}` で 1〜50 件の一括作成が可能(全件検証後に作成、1 件でも不正なら何も作らない)
- `reminder complete` / `uncomplete` は `--id` を複数指定で一括処理(1 つでも無効なら何も変更されない)
- `reminder create` / `event create` は重複(同 title + 同期限/同時刻)を検出すると `warning: {code: "DUPLICATE_SUSPECTED", duplicateOf: ID}` を返す。`--if-duplicate skip` で「重複時は作成せず既存を返す」冪等動作になる(リトライ時に使う)
- `delete` の応答には `deletedItem`(削除前のスナップショット)が含まれる
- `reminder list` の既定 `status` は `open`
- `event list` は `--start` と `--end` が必須
- 繰り返しイベントの `get` / `update` / `delete` は `id` に加えて `occurrenceDate` を指定する
- 繰り返しイベントの `update` / `delete` で `--span future` を指定すると以降のオカレンスも変更(デフォルト: `this`)
- `event create` / `event update` では `alarms` で通知を設定できる(例: `[{"offsetMinutes":-15}]` = 15分前通知)
- `event create` / `event update` では `structuredLocation` で地図表示用の緯度経度付き場所を設定できる
- `reminder create` / `reminder update` では `tags` で `#xxx` 形式のタグを設定できる(`notes` 末尾に埋め込まれる)
- `reminder create` / `reminder update` では `location` で位置ベースのリマインダー(geofence)を設定できる。`proximity` は `"enter"` か `"leave"`
- `reminder list --tag <tag>` でタグフィルタが可能(複数指定で AND マッチ)

## 推奨フロー

### Reminder

1. 追加は `listTitle` 指定で 1 コマンド: `eventkit reminder create --input-json '{"title":"...","listTitle":"買い物"}'`(名前が外れたらエラーの候補一覧から選び直す)
2. 探索: `eventkit reminder list [--list-title <name>] [--query "..."] --limit 10`
3. 必要なら `eventkit reminder get --id <REMINDER_ID>`
4. 変更時は `eventkit reminder update --id <REMINDER_ID> --input-json '<json>'`
5. 完了は `eventkit reminder complete --id <ID> [--id <ID2> ...]`、戻しは `eventkit reminder uncomplete --id <ID>`

### Reminder List

1. `eventkit reminder-list list --writable-only --include-sources`
2. 詳細取得: `eventkit reminder-list get --id <LIST_ID>`
3. 作成: `eventkit reminder-list create --input-json '{"title":"新リスト"}'`
4. 削除: `eventkit reminder-list delete --id <LIST_ID>`

### Calendar

1. `eventkit calendar list --writable-only`
2. 詳細取得: `eventkit calendar get --id <CALENDAR_ID>`

### Event

1. 追加は `calendarTitle` 指定で 1 コマンド: `eventkit event create --input-json '{"title":"...","calendarTitle":"仕事","start":"...","end":"..."}'`
2. 一覧: `eventkit event list --start today --end tomorrow [--calendar-title <name>]`
3. 必要なら `eventkit event get --id <EVENT_ID> --occurrence-date <OCCURRENCE_DATE>`
4. 変更時は `eventkit event update --id <EVENT_ID> --occurrence-date <OCCURRENCE_DATE> --input-json '<json>'`
5. 空き時間検索: `eventkit event find-free-slots --start <ISO|相対> --end <ISO|相対> [--min-duration <minutes>]`

### Agenda(今日の予定 + タスク)

```bash
eventkit agenda                  # 今日のイベント + 期限到来/期限切れリマインダー
eventkit agenda --date tomorrow  # 明日
```

## 代表例

```bash
eventkit reminder create --input-json '{"title":"牛乳を買う","listTitle":"買い物","priority":"medium"}'
```

```bash
eventkit reminder create --input-json '{"items":[{"title":"卵","listTitle":"買い物"},{"title":"パン","listTitle":"買い物"}]}'
```

```bash
eventkit reminder create --input-json '{"title":"資料提出","listTitle":"仕事","dueDate":"tomorrow"}'
```

```bash
eventkit reminder complete --id ID_1 --id ID_2 --id ID_3
```

```bash
eventkit event list --start today --end +7d --limit 50
```

```bash
eventkit event create --input-json '{"title":"会議","calendarTitle":"仕事","start":"2026-04-10T14:00:00+09:00","end":"2026-04-10T15:00:00+09:00","alarms":[{"offsetMinutes":-15}]}'
```

```bash
eventkit event create --if-duplicate skip --input-json '{"title":"会議","calendarTitle":"仕事","start":"2026-04-10T14:00:00+09:00","end":"2026-04-10T15:00:00+09:00"}'
```

```bash
eventkit reminder list --tag shopping --limit 20
```

```bash
eventkit reminder create --input-json '{"title":"帰宅時にゴミ出し","listTitle":"Inbox","location":{"title":"自宅","latitude":35.6895,"longitude":139.6917,"radius":100,"proximity":"enter"}}'
```

```bash
eventkit event create --input-json '{"title":"対面会議","calendarTitle":"仕事","start":"2026-04-10T14:00:00+09:00","end":"2026-04-10T15:00:00+09:00","structuredLocation":{"title":"渋谷オフィス","latitude":35.6595,"longitude":139.7005}}'
```

## エラー時の扱い

エラー応答の `hint` に復旧手順が入っている。まず `hint` と `details` に従う。

- `PERMISSION_DENIED`: システム設定の Calendars / Reminders 権限を案内する
- `NOT_FOUND`: ID 失効 → `list` で再取得。名前解決失敗 → `details.candidateIds` / `candidateTitles` から選び直す
- `INVALID_ARGUMENT`: 引数を見直す。名前が曖昧なら `details.candidateIds` から ID 指定に切り替える。`details.missingIds` は無効 ID の一覧
- `JSON_INPUT_INVALID`: `details.field` が問題のフィールド(一括作成では `items[2].title` 形式)
- `SOURCE_NOT_WRITABLE`: `--writable-only` 付きの list / calendar から選び直す
- `SAVE_FAILED`: 一時失敗の可能性があるため再試行し、それでも失敗するならユーザーに報告する(再試行は `--if-duplicate skip` 推奨)
