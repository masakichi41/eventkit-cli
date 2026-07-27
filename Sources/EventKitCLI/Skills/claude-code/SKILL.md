---
name: eventkit-cli
description: Operate Apple Reminders and Apple Calendar via the eventkit JSON-only CLI on macOS. Use when the user asks to add, list, update, complete, or delete reminders, tasks, or calendar events; set deadlines or alarms; check today's agenda or schedule; find free time slots; create location-based (geofence) reminders; or manage reminder lists and calendars on a Mac.
allowed-tools: "Bash(eventkit *)"
homepage: https://github.com/masakichi41/eventkit-cli
---

# eventkit-cli

`eventkit` は macOS の EventKit を介して Apple Reminders と Apple Calendar を操作する JSON-only の CLI である。
出力は常に `{"ok": true, ...}` か `{"ok": false, "error": {...}}` の envelope で返る。
変更系は必ず ID 指定。AI は ID を推測で作らない。

## When to use

ユーザーが日本語/英語のいずれで話しかけても、以下のパターンに該当するときにこのスキルを使う。

| ユーザー指示の例 | 使うコマンド |
|---|---|
| 「明日 14 時に会議」「来週火曜にランチ」「30 分の打ち合わせ予定」 | `event create` |
| 「会議の 15 分前に通知」「アラーム付きで」 | `event create` / `update` に `alarms` |
| 「会議場所は渋谷オフィス」「住所付きで予定登録」 | `event create` / `update` に `location` / `structuredLocation` |
| 「牛乳買う」「○○リストに追加」「忘れないようメモ」 | `reminder create` |
| 「明日までに○○」「期限明日」「金曜が〆切」 | `reminder create` に `dueDate` |
| 「自宅に着いたら○○」「○○に到着したら通知」 | `reminder create` に `location` (geofence) |
| 「タグ買い物で」「#shopping で」 | `reminder create` に `tags` |
| 「今日の予定は」「今日やることまとめて」 | `agenda`(イベント+期限/超過リマインダーを 1 コマンドで) |
| 「今週の予定」「○月○日の予定」 | `event list`(`--start today --end +7d` など相対指定可) |
| 「14-17 時で 1 時間空き」「○時から○時で 30 分の空き」 | `event find-free-slots` |
| 「未完了タスク」「○○リストの中身」「タグ○○のタスク」 | `reminder list` |
| 「会議を 15 時に変更」「タイトル変更」「期限を明日に」 | `event update` / `reminder update` |
| 「会議終わった」「これ済み」「タスク完了」 | `reminder complete` |
| 「やっぱり戻す」「未完了に戻して」 | `reminder uncomplete` |
| 「会議キャンセル」「予定取り消し」「タスク削除」 | `event delete` / `reminder delete`（ユーザー確認後） |
| 「『○○』リスト作って」「リスト追加」 | `reminder-list create` |
| 「リスト一覧」「カレンダー一覧」 | `reminder-list list` / `calendar list` |

## When NOT to use

- 人間向けの整形済みテキスト出力（このスキルは JSON のみ）
- イベントの繰り返しルールを新規作成・変更（読み取りは可、書き込み未対応）
- リマインダーの繰り返しルール設定（未対応）
- リマインダーの時刻ベース通知「30 分前に通知」など（EventKit 側の挙動が不安定で未対応）。**代わりに同等内容を `event create` で alarm 付きとして提案する**
- リマインダーのタグを Apple Reminders アプリの「本物のタグ」と完全連動させたいとき（このスキルのタグは `notes` 内 `#xxx` の疑似実装）
- イベントの参加者 (attendees) 管理（EventKit 公開 API で未サポート）

## Prerequisites

- macOS 13 以降。`eventkit` バイナリが PATH 上にあること
- 初回実行時に macOS が Calendars / Reminders 権限を要求する。拒否されると `PERMISSION_DENIED` (exit 3)
- 日時は ISO 8601 + オフセット(例: `2026-05-09T14:00:00+09:00`)。終日イベントと date-only 期限のみ `YYYY-MM-DD`。相対トークン `today` / `tomorrow` / `yesterday` / `+Nd` / `+Nh` も全日時入力で使える(詳細は Field reference)
- 出力 envelope:
  - 成功: `{"ok": true, "item": {...}}` / `{"ok": true, "items": [...], "count": N, "hasMore": B}` / `{"ok": true, "deletedId": "...", "deletedItem": {...}}`
  - 相対トークンを使った list 系には `"resolvedRange"` が付き、期間解釈を検証できる
  - 失敗: `{"ok": false, "error": {"code": "...", "message": "...", "hint": "...", "details": {...}}}`
  - **エラー時はまず `hint`(復旧手順)と `details`(`field` / `candidateIds` / `candidateTitles` / `missingIds` 等)を読んで自己修正する。同じ入力を盲目的にリトライしない**

## Mandatory flow

ID は短期間のみ有効。古い ID をキャッシュして再利用しない。**名前(listTitle / calendarTitle)で足りる操作は discovery を省略して 1 exec で済ませ、ID が必要な操作(update / complete / delete)だけ直前の `list` で ID を取る。**

### Reminder

1. 追加: `reminder create` に `listTitle`(または `listId`)。名前が外れてもエラーの `details.candidateTitles` に実在リストが返るので、そこから選んで再実行できる
2. 探索: `eventkit reminder list [--list-title <name>] [--query "..."] [--tag <tag>] [--status open|completed|all]`
3. 詳細が必要なら: `eventkit reminder get --id <REMINDER_ID>`
4. 変更: `eventkit reminder {update|complete|uncomplete|delete}` は直前の `list` / `get` で取った ID を使う

### Event

1. 追加: `event create` に `calendarTitle`(または `calendarId`)
2. 探索(更新/削除時は必須): `eventkit event list --start <ISO|相対> --end <ISO|相対> [--calendar-title <name>] [--query "..."]`
3. 詳細が必要なら: `eventkit event get --id <ID> --occurrence-date <OCC>`
4. 変更: `eventkit event {update|delete} --id <ID> --occurrence-date <OCC>`

繰り返しイベントの `update` / `delete` には `--occurrence-date` を必ず渡す(`event list` の出力に同梱されている)。デフォルトは指定オカレンスのみ変更。「以降すべて変更したい」とユーザーが明示したときだけ `--span future`。

非繰り返しイベントでも `--occurrence-date` を渡して構わない(無視される)。`list` の出力から `id` + `occurrenceDate` をセットで渡すパターンに統一すれば分岐不要。

## Choosing the destination (listTitle / calendarTitle)

ユーザーがリスト名やカレンダー名を明示しなかった場合でも、**機械的に先頭のリストを選ばない**。依頼内容に合う名前を推定して `listTitle` / `calendarTitle` で指定し、外れたらエラーの候補一覧(`details.candidateTitles`)から選び直す。

### Reminder の追加先選択ルール

1. ユーザーがリスト名を明示(「買い物リストに」「Inbox に」)→ その名前を `listTitle` に
2. 依頼の意味内容に対応するリストがありそう(「牛乳を買う」→「買い物」「Shopping」、「企画書」→「仕事」「Work」)→ そのリスト名を `listTitle` に。外れたら候補一覧から意味的に最も近いものを選んで再実行
3. 見当がつかない → `reminder-list list --writable-only` で一覧を見て、`Inbox` / `リマインダー` / `Reminders` / `Tasks` / `Default` などの汎用リストを選ぶ。書き込み可能リストが 1 つしかなければそれを採用
4. 候補が 2 つ以上あって判断がつかない → リスト名の選択肢をユーザーに提示して確認を取る(**勝手に選ばない**)

### Event の追加先選択ルール

1. ユーザーがカレンダー名を明示(「仕事のカレンダーに」「個人で」)→ `calendarTitle` に
2. 依頼の文脈に対応するカレンダー(「打ち合わせ」「定例」→ Work / 仕事、「歯医者」「家族の○○」→ Personal / 家族)→ `calendarTitle` で指定し、外れたら候補から選び直す
3. 見当がつかない → `calendar list --writable-only` で一覧を見て、`Personal` / `個人` / `Home` などの書き込み可能な個人カレンダーを選ぶ
4. 判断がつかない → カレンダー名の選択肢をユーザーに提示して確認

### 共有カレンダーへの注意

`isWritable: true` でも `Holidays` / 共有 / チーム名のカレンダーには、ユーザーが明示しない限り書き込まない。他人にも見える / 通知が飛ぶ可能性があるため。

## Recipes

### 1. リマインダー追加(最頻出)

ユーザー: 「牛乳買うリマインダー」「○○リストに『資料準備』追加して」

リスト名を `listTitle` で直接指定する。discovery 不要で 1 exec:

```bash
eventkit reminder create --input-json '{
  "title": "牛乳を買う",
  "listTitle": "買い物"
}'
```

名前が外れたら `NOT_FOUND` の `details.candidateTitles` に実在リスト一覧が返るので、依頼内容に合うものを選んで再実行する(「Choosing the destination」参照)。

複数まとめて追加(1-50 件。全件検証してから作成、1 件でも不正なら何も作られない):

```json
{"items": [
  {"title": "卵", "listTitle": "買い物"},
  {"title": "牛乳", "listTitle": "買い物"},
  {"title": "パン", "listTitle": "買い物"}
]}
```

期限付き(相対トークン可):

```json
{"title": "資料準備", "listTitle": "仕事", "dueDate": "tomorrow"}
```

時刻付き期限:

```json
{"title": "薬を飲む", "listTitle": "Inbox", "dueDate": "2026-05-09T20:00:00+09:00"}
```

優先度付き(`none|low|medium|high`):

```json
{"title": "重要タスク", "listTitle": "仕事", "priority": "high"}
```

タグ付き:

```json
{"title": "牛乳と卵", "listTitle": "買い物", "tags": ["shopping", "home"]}
```

### 2. 予定を入れる

ユーザー: 「明日 14 時に田中さんと打ち合わせ」「来週火曜 15:30 から 1 時間の会議」

カレンダー名を `calendarTitle` で直接指定する。仕事の予定なら Work / 仕事、私用なら Personal / 個人(「Choosing the destination」参照)。名前が外れたら候補一覧がエラーで返る:

```bash
eventkit event create --input-json '{
  "title": "田中さんと打ち合わせ",
  "calendarTitle": "仕事",
  "start": "2026-05-09T14:00:00+09:00",
  "end":   "2026-05-09T15:00:00+09:00"
}'
```

終日予定:

```json
{"title": "出張", "calendarTitle": "仕事", "start": "2026-05-12", "end": "2026-05-13"}
```

`start` と `end` の形式は揃える(混在は `INVALID_ARGUMENT`)。終日の `end` は inclusive(単日は `start` と `end` を同じ日付に)。

タイムアウト等で前回の create の結果が不明なままリトライするときは、二重作成を防ぐ:

```bash
eventkit event create --if-duplicate skip --input-json '{...同じ内容...}'
```

### 3. 通知付きの会議

ユーザー: 「会議の 15 分前に通知」「30 分前にアラーム」「直前と 1 時間前にアラーム」

```json
{
  "title": "会議",
  "calendarId": "CAL_ID",
  "start": "2026-05-09T14:00:00+09:00",
  "end":   "2026-05-09T15:00:00+09:00",
  "alarms": [{"offsetMinutes": -15}, {"offsetMinutes": -60}]
}
```

`offsetMinutes` は負の値で「N 分前」。複数指定可。**リマインダーの時刻通知は未対応なので、ユーザーが「○分前に通知してほしい」と言ったタスクは `event` として提案するのが基本。**

### 4. 場所付きの予定（地図表示）

ユーザー: 「会議場所は渋谷オフィスで」「打ち合わせ場所はカフェ XX」

文字列だけで十分なとき:

```json
{"title": "対面会議", "calendarId": "CAL_ID", "start": "...", "end": "...", "location": "渋谷オフィス"}
```

地図表示まで欲しい / ナビゲートしたいとき:

```json
{
  "title": "対面会議",
  "calendarId": "CAL_ID",
  "start": "2026-05-09T14:00:00+09:00",
  "end":   "2026-05-09T15:00:00+09:00",
  "location": "渋谷オフィス",
  "structuredLocation": {
    "title": "渋谷オフィス",
    "latitude": 35.6595,
    "longitude": 139.7005
  }
}
```

座標が分からないときは `location`（文字列）のみで作り、必要に応じて後でユーザーに座標を確認する。**推測の座標を入れない。**

### 5. 位置リマインダー（geofence）

ユーザー: 「家に着いたらゴミ出し通知」「コンビニに寄ったら思い出させて」

```json
{
  "title": "ゴミ出し",
  "listId": "LIST_ID",
  "location": {
    "title": "自宅",
    "latitude": 35.6895,
    "longitude": 139.6917,
    "radius": 100,
    "proximity": "enter"
  }
}
```

`proximity` は `"enter"`（到着時）か `"leave"`（出発時）必須。座標が不明なら、推測せずユーザーに確認するか、住所からおおよその位置をユーザーに提示して合意を取る。

### 6. 今日の予定・期間の予定を一覧

ユーザー: 「今日のスケジュール」「今日やること」

`agenda` 1 コマンドで、その日のイベント + 期限到来リマインダー + 期限切れ(overdue)リマインダーをまとめて取る:

```bash
eventkit agenda                  # 今日
eventkit agenda --date tomorrow  # 明日
eventkit agenda --no-overdue     # 期限切れを省く
```

応答: `{"ok":true,"date":"...","range":{...},"events":[...],"eventCount":N,"dueReminders":[...],"dueReminderCount":N,"overdueReminders":[...],"overdueReminderCount":N}`(各 50 件まで。Count が配列長より大きければ切り捨てが起きている)

イベントだけ・期間指定なら `event list`。期間計算は相対トークンで CLI に任せる:

```bash
# 今日 1 日
eventkit event list --start today --end tomorrow

# 今週 7 日分。ヒット数が多そうなら --limit を上げる
eventkit event list --start today --end +7d --limit 50

# カレンダーを名前で絞る
eventkit event list --start today --end tomorrow --calendar-title 仕事
```

応答の `resolvedRange` で CLI の期間解釈を検証できる。巨大な期間(1 ヶ月超など)を一度に取らないこと。トークン消費が膨らむ。

### 7. 空き時間検索

ユーザー: 「14-17 時で 1 時間空いてる時間」「明日午前で 30 分空き」

```bash
eventkit event find-free-slots \
  --start 2026-05-09T14:00:00+09:00 \
  --end   2026-05-09T17:00:00+09:00 \
  --min-duration 60
```

`--min-duration` は分単位、デフォルト 30。複数カレンダー横断は `--calendar-id` を繰り返し指定。

### 8. 完了 / 未完了戻し / 削除

ユーザー: 「会議終わった」「やっぱり戻す」「予定キャンセル」「3 つとも完了にして」

```bash
eventkit reminder complete   --id <REMINDER_ID>
# 複数まとめて 1 exec(1 つでも ID が無効なら何も変更されず details.missingIds が返る)
eventkit reminder complete   --id <ID_1> --id <ID_2> --id <ID_3>
eventkit reminder uncomplete --id <REMINDER_ID>
eventkit reminder delete     --id <REMINDER_ID>
```

```bash
# 非繰り返しイベントの削除
eventkit event delete --id <EVENT_ID>

# 繰り返しイベントの単一オカレンス削除
eventkit event delete --id <EVENT_ID> --occurrence-date <OCC>
```

`delete` はユーザーの明示的な確認が取れている場合のみ実行する。曖昧な指示なら確認を返す。応答の `deletedItem` に削除した内容のスナップショットが入るので、「○○を削除しました」と正確に報告する。

### 9. 繰り返しイベントの単一オカレンス変更

ユーザー: 「明日の定例だけ 15 時に変更」「来週の打ち合わせだけスキップ」

```bash
# Step 1: 該当オカレンスの id と occurrenceDate を取得
eventkit event list \
  --start 2026-05-09T00:00:00+09:00 \
  --end   2026-05-10T00:00:00+09:00 \
  --calendar-id CAL_ID
```

```bash
# Step 2: そのオカレンスだけ更新（デフォルトで .thisEvent span）
eventkit event update --id <ID> --occurrence-date <OCC> --input-json '{
  "start": "2026-05-09T15:00:00+09:00",
  "end":   "2026-05-09T16:00:00+09:00"
}'
```

ユーザーが「以降すべて変更してほしい」と明示したときだけ `--span future`。

### 10. 新しいリスト/カレンダー作成

ユーザー: 「『買い物』リスト作って」

```bash
# source 候補と既存リストを確認
eventkit reminder-list list --writable-only --include-sources
```

```bash
# 既定 source で作成
eventkit reminder-list create --input-json '{"title": "買い物"}'

# source を明示する場合
eventkit reminder-list create --input-json '{"title": "買い物", "sourceId": "SOURCE_ID"}'
```

カレンダーの作成は本 CLI では未対応。Apple Calendar アプリから作るようユーザーに案内する。

## Field reference

### 日時

- 時刻付き: `2026-05-09T14:00:00+09:00`(オフセット必須。オフセット無しは `INVALID_ARGUMENT`)
- 日付のみ: `2026-05-09`(終日イベントの `start`/`end`、reminder の date-only `dueDate`)
- 相対トークン: `today` / `tomorrow` / `yesterday` / `+Nd` / `-Nd` / `+Nh` / `-Nh`。日付系トークンはローカル日境界(00:00)に、`+Nh` は現在時刻起点に解決される。date-only 文脈(`dueDate`、終日 `start`/`end`)では `+Nh` は不可
- イベントの `start` と `end` は同形式に揃える(混在不可)。`start: "tomorrow"` は date-only 解決なので終日イベントになる
- 期限を「明日」と言われたら `dueDate: "tomorrow"` をそのまま渡せばよい。自前で日付計算しない

### 追加先の指定(listId / listTitle、calendarId / calendarTitle)

- `listId` / `calendarId`: ID 直指定(従来通り)
- `listTitle` / `calendarTitle`: 書き込み可能なリスト/カレンダーを名前で指定(大文字小文字無視・完全一致)。ID と名前の同時指定は `INVALID_ARGUMENT`
- 見つからない(`NOT_FOUND`)/ 同名複数(`INVALID_ARGUMENT`)→ `details.candidateIds` / `candidateTitles`(並行配列)に候補が入るので、そこから選んで再実行

### 重複ガード(create)

- `reminder create` / `event create` は疑わしい重複(reminder: 同リスト・同 title・同 dueDate の open / event: 同カレンダー・同 title・同 start/end)を検出すると、作成は行いつつ応答に `"warning": {"code": "DUPLICATE_SUSPECTED", "duplicateOf": "<既存ID>"}` を付ける
- `--if-duplicate skip` 指定時は、重複があれば作成せず既存アイテムを `"skipped": true` 付きで返す。**結果不明のままリトライするときはこれを付けて冪等にする**(バッチ `items` とは併用不可)

### update の挙動

- 未指定 → 変更しない
- `null` → クリア
- 配列を渡す → 全置換

完了状態は `update` ではなく `reminder complete` / `reminder uncomplete` で扱う。

### Reminder.priority

`"none"` / `"low"` / `"medium"` / `"high"`

### Reminder.tags

```json
"tags": ["shopping", "home"]
```

`notes` 末尾に `#shopping #home` 形式で永続化される。`reminder list --tag shopping --tag home` でフィルタ可能（複数指定 = AND マッチ）。

### Reminder.location (geofence)

```json
{"title": "...", "latitude": N, "longitude": N, "radius": M, "proximity": "enter|leave"}
```

`proximity` 必須。`update` で `null` を渡すと geofence 削除。

### Event.alarms

```json
"alarms": [{"offsetMinutes": -15}]
```

負の値が「N 分前」。複数指定可。`update` で `[]` または `null` を渡すと全削除。

### Event.location / structuredLocation

- `location`: 文字列。Apple Calendar で自由テキスト表示
- `structuredLocation`: `{"title": "...", "latitude": N, "longitude": N, "radius"?: M}`。Apple Calendar 上で地図表示
- 併用可。文字列だけでよければ `location` のみ
- `update` で `structuredLocation: null` で削除

## Errors

エラーには `hint`(次の一手)と `details`(機械可読の文脈)が付く。まずそれに従って自己修正する。

| code | exit | 対処 |
|---|---|---|
| `PERMISSION_DENIED` | 3 | ユーザーに「システム設定 > プライバシーとセキュリティ > カレンダー / リマインダー」で許可するよう案内 |
| `NOT_FOUND` | 4 | ID 失効 → `list` で再取得。名前解決失敗(`listTitle` 等)→ `details.candidateIds` / `candidateTitles` から選び直す |
| `INVALID_ARGUMENT` | 2 | 引数を見直す。名前が曖昧(同名複数)な場合は `details.candidateIds` から ID 指定に切り替える。`details.missingIds` があれば該当 ID が無効 |
| `JSON_INPUT_INVALID` | 2 | `details.field` が問題のフィールド(バッチでは `items[2].title` 形式)。そのフィールドだけ直して再実行 |
| `DATE_RANGE_INVALID` | 2 | `start >= end` など。期間を見直す |
| `SOURCE_NOT_WRITABLE` | 5 | 読み取り専用の list / calendar に書こうとしている。`--writable-only` で選び直す |
| `SAVE_FAILED` | 5 | EventKit 保存失敗。一時的問題なら再試行、続くようならユーザーに報告。バッチ途中失敗時は `details.createdIds` に作成済み ID が入る |
| `UNSUPPORTED_FEATURE` | 6 | 仕様上対象外(reminder の recurrence 書き込み等)。代替手段を提案 |

## Don't do

- ユーザー確認なしに `delete` を実行しない
- 古い ID をキャッシュして再利用しない。名前で足りる場面は `listTitle` / `calendarTitle`、ID が要る場面は直前の `list` で取り直す
- `event list` の期間を 1 ヶ月超で一度に指定しない
- 変更対象が曖昧なまま `update` / `delete` をしない(先に `list` または `get` で対象を確定)
- 推測で座標値や ID を作らない(不明なら `list` で取得するかユーザーに確認)
- リマインダーに時刻ベースアラームを付けようとしない(未対応。代わりに `event` を提案)
- `reminder-list create` のとき推測の `sourceId` を渡さない(`--include-sources` で取得するか省略)
- 書き込み先が決められないとき先頭のリスト/カレンダーを機械的に選ばない(「Choosing the destination」のルールで選ぶ。判断がつかなければユーザー確認)
- 共有カレンダー(`Holidays` / チーム共有 / 共同所有のカレンダー)にユーザーの明示なしで書き込まない
- create のエラーや結果不明を解析せず同じ入力でリトライしない(リトライは `--if-duplicate skip` で冪等にする)

## Token economy

- 「今日の予定 + やること」は `agenda` 1 回で取る(event list + reminder list を別々に呼ばない)
- 追加先が名前で分かるなら `listTitle` / `calendarTitle` で 1 exec(discovery を省く)
- 複数リマインダーの追加は `items` バッチ、複数完了は `--id` 複数指定で 1 exec にまとめる
- `--limit` を活用(`reminder list` / `event list` のデフォルト 10)
- 一覧だけで判断できるなら `get` を呼ばない
- `event list` の期間は最小限(「今日」「今週」程度)。期間計算は相対トークンで CLI に任せる
- `reminder list` のデフォルト `--status open` を活かし、完了済みを取らない
