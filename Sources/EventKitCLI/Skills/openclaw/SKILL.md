---
name: eventkit-cli
description: Operate Apple Reminders and Apple Calendar via the eventkit JSON-only CLI on macOS. Use when the user asks to add, list, update, complete, or delete reminders or calendar events; set deadlines or alarms; find free time slots; or manage reminder lists and calendars on a Mac.
version: 0.1.0
emoji: 📅
homepage: https://github.com/masakichi41/eventkit-cli
metadata:
  openclaw:
    os: ["macos"]
    requires:
      bins: ["eventkit"]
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
| 「今週の予定」「今日何あったっけ」「○月○日の予定」 | `event list`（期間を計算して `--start` / `--end`） |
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
- 日時はすべて ISO 8601 + オフセット（例: `2026-05-09T14:00:00+09:00`）。終日イベントとリマインダーの date-only 期限のみ `YYYY-MM-DD` 形式
- 出力 envelope:
  - 成功: `{"ok": true, "item": {...}}` / `{"ok": true, "items": [...], "count": N, "hasMore": B}` / `{"ok": true, "deletedId": "..."}`
  - 失敗: `{"ok": false, "error": {"code": "...", "message": "...", "details": {...}}}`

## Mandatory flow

ID は短期間のみ有効。変更系コマンドは必ず直前の `list` / `get` で取った ID を使う。古い ID をキャッシュして再利用しない。

### Reminder

1. リスト発見: `eventkit reminder-list list --writable-only`
2. 対象探索: `eventkit reminder list --list-id <LIST_ID> [--query "..."] [--tag <tag>] [--status open|completed|all]`
3. 詳細が必要なら: `eventkit reminder get --id <REMINDER_ID>`
4. 変更: `eventkit reminder {create|update|complete|uncomplete|delete} ...`

### Event

1. カレンダー発見: `eventkit calendar list --writable-only`
2. 対象探索（更新/削除時のみ必須）: `eventkit event list --start <ISO> --end <ISO> [--calendar-id <CAL_ID>] [--query "..."]`
3. 詳細が必要なら: `eventkit event get --id <ID> --occurrence-date <OCC>`
4. 変更: `eventkit event {create|update|delete} ...`

繰り返しイベントの `update` / `delete` には `--occurrence-date` を必ず渡す（`event list` の出力に同梱されている）。デフォルトは指定オカレンスのみ変更。「以降すべて変更したい」とユーザーが明示したときだけ `--span future`。

非繰り返しイベントでも `--occurrence-date` を渡して構わない（無視される）。`list` の出力から `id` + `occurrenceDate` をセットで渡すパターンに統一すれば分岐不要。

## Choosing the destination (listId / calendarId)

ユーザーがリスト名やカレンダー名を明示しなかった場合でも、**`items[0]` を機械的に選ばない**。`reminder-list list` / `calendar list` の各項目の `title` と `source.title` を読み、依頼内容に最も合うものを選ぶ。

### Reminder の `listId` 選択ルール

上から順に判定して最初に該当したものを採用する。

1. ユーザーがリスト名を明示している（例: 「買い物リストに」「Inbox に」） → タイトル一致のリスト
2. 依頼の意味的内容に対応するリストがある（例: 「牛乳を買う」→「買い物」「Shopping」、「企画書」→「仕事」「Work」、「ジムの予約」→「Health」） → 内容一致のリスト
3. 上記で決まらない場合、汎用的に使われていそうな書き込み可能リストを選ぶ。優先候補のシグナル:
   - タイトルが `Inbox` / `リマインダー` / `Reminders` / `Tasks` / `Default`
   - そうしたリストが無く、書き込み可能リストが 1 つしかない → そのリストを採用
4. 候補が 2 つ以上あって判断がつかないとき → リスト名の選択肢をユーザーに提示して確認を取る（**勝手に選ばない**）

### Event の `calendarId` 選択ルール

1. ユーザーがカレンダー名を明示している（例: 「仕事のカレンダーに」「個人で」） → タイトル一致のカレンダー
2. 依頼の文脈に対応するカレンダーがある（例: 「打ち合わせ」「定例」「商談」→ Work / 仕事、「歯医者」「家族の○○」→ Personal / 家族、共有チームのイベント→ そのチーム名のカレンダー）
3. 上記で決まらない場合、書き込み可能な個人カレンダーを選ぶ。優先候補のシグナル:
   - タイトルが `Personal` / `個人` / `自分` / `Calendar` / `Home`
   - `source.title` が `iCloud` で書き込み可能なものは個人寄り
   - 1 つしか書き込み可能カレンダーが無い → それを採用
4. 候補が 2 つ以上あって判断がつかないとき → カレンダー名の選択肢をユーザーに提示して確認を取る

### 共有カレンダーへの注意

`isWritable: true` でも `Holidays` / 共有 / チーム名のカレンダーには、ユーザーが明示しない限り書き込まない。他人にも見える / 通知が飛ぶ可能性があるため。

### 判断の手順

1. `reminder-list list --writable-only` または `calendar list --writable-only` を呼ぶ
2. items を `title` / `source.title` ごと走査し、上のルールで適切なものを選ぶ
3. 確証が持てない場合は候補を提示してユーザーに確認

## Recipes

### 1. リマインダー追加（最頻出）

ユーザー: 「牛乳買うリマインダー」「○○リストに『資料準備』追加して」

```bash
eventkit reminder-list list --writable-only
```

`items` から「Choosing the destination」のルールで適切なリストを選ぶ。「○○リストに」と明示されているならタイトル一致、明示されていなければ依頼内容に合うリスト（買い物 / 仕事 / Inbox 等）を選ぶ。**先頭要素を機械的に選ばない。**

```bash
eventkit reminder create --input-json '{
  "title": "牛乳を買う",
  "listId": "LIST_ID"
}'
```

期限付き:

```json
{"title": "資料準備", "listId": "LIST_ID", "dueDate": "2026-05-09"}
```

時刻付き期限:

```json
{"title": "薬を飲む", "listId": "LIST_ID", "dueDate": "2026-05-09T20:00:00+09:00"}
```

優先度付き（`none|low|medium|high`）:

```json
{"title": "重要タスク", "listId": "LIST_ID", "priority": "high"}
```

タグ付き:

```json
{"title": "牛乳と卵", "listId": "LIST_ID", "tags": ["shopping", "home"]}
```

### 2. 予定を入れる

ユーザー: 「明日 14 時に田中さんと打ち合わせ」「来週火曜 15:30 から 1 時間の会議」

```bash
eventkit calendar list --writable-only
```

`items` から「Choosing the destination」のルールで適切なカレンダーを選ぶ。仕事の予定なら Work / 仕事、私用なら Personal / 個人。ユーザーが明示していないかつ判断がつかない場合は候補を提示して確認する。共有カレンダー (`Holidays` / チーム名) には明示なしで書かない。

```bash
eventkit event create --input-json '{
  "title": "田中さんと打ち合わせ",
  "calendarId": "CAL_ID",
  "start": "2026-05-09T14:00:00+09:00",
  "end":   "2026-05-09T15:00:00+09:00"
}'
```

終日予定:

```json
{"title": "出張", "calendarId": "CAL_ID", "start": "2026-05-12", "end": "2026-05-13"}
```

`start` と `end` の形式は揃える（混在は `INVALID_ARGUMENT`）。終日の `end` は inclusive（単日は `start` と `end` を同じ日付に）。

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

### 6. 期間指定で予定を一覧

ユーザー: 「今日のスケジュール」「今週の予定」「来週の月曜日」

期間は **ローカル時刻 + オフセット**で計算する。

```bash
# 今日 1 日
eventkit event list \
  --start 2026-05-08T00:00:00+09:00 \
  --end   2026-05-09T00:00:00+09:00
```

```bash
# 今週（月〜日）。ヒット数が多そうなら --limit を上げる
eventkit event list \
  --start 2026-05-04T00:00:00+09:00 \
  --end   2026-05-11T00:00:00+09:00 \
  --limit 50
```

巨大な期間（1 ヶ月超など）を一度に取らないこと。トークン消費が膨らむ。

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

ユーザー: 「会議終わった」「やっぱり戻す」「予定キャンセル」

```bash
eventkit reminder complete   --id <REMINDER_ID>
eventkit reminder uncomplete --id <REMINDER_ID>
eventkit reminder delete     --id <REMINDER_ID>
```

```bash
# 非繰り返しイベントの削除
eventkit event delete --id <EVENT_ID>

# 繰り返しイベントの単一オカレンス削除
eventkit event delete --id <EVENT_ID> --occurrence-date <OCC>
```

`delete` はユーザーの明示的な確認が取れている場合のみ実行する。曖昧な指示なら確認を返す。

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

- 時刻付き: `2026-05-09T14:00:00+09:00`（オフセット必須。オフセット無しは `INVALID_ARGUMENT`）
- 日付のみ: `2026-05-09`（終日イベントの `start`/`end`、reminder の date-only `dueDate`）
- イベントの `start` と `end` は同形式に揃える（混在不可）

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

| code | exit | 対処 |
|---|---|---|
| `PERMISSION_DENIED` | 3 | ユーザーに「システム設定 > プライバシーとセキュリティ > カレンダー / リマインダー」で許可するよう案内 |
| `NOT_FOUND` | 4 | ID が失効した可能性。`list` で再取得してリトライ |
| `INVALID_ARGUMENT` | 2 | 引数を見直す。日時オフセット忘れ、必須項目欠落、`start`/`end` 形式混在 |
| `JSON_INPUT_INVALID` | 2 | 入力 JSON 構文または shape を修正 |
| `DATE_RANGE_INVALID` | 2 | `start >= end` など。期間を見直す |
| `SOURCE_NOT_WRITABLE` | 5 | 読み取り専用の list / calendar に書こうとしている。`--writable-only` で選び直す |
| `SAVE_FAILED` | 5 | EventKit 保存失敗。一時的問題なら再試行、続くようならユーザーに報告 |
| `UNSUPPORTED_FEATURE` | 6 | 仕様上対象外（reminder の recurrence 書き込み等）。代替手段を提案 |

## Don't do

- ユーザー確認なしに `delete` を実行しない
- 古い ID をキャッシュして再利用しない（変更前に `list` を呼び直す）
- `event list` の期間を 1 ヶ月超で一度に指定しない
- 存在確認なしに `update` / `delete` をしない（先に `list` または `get`）
- 推測で座標値や ID を作らない（不明なら `list` で取得するかユーザーに確認）
- リマインダーに時刻ベースアラームを付けようとしない（未対応。代わりに `event` を提案）
- `reminder-list create` のとき推測の `sourceId` を渡さない（`--include-sources` で取得するか省略）
- `reminder-list list` / `calendar list` の `items[0]` を機械的に追加先にしない（依頼内容に合うリスト/カレンダーを選ぶ。判断がつかなければユーザー確認）
- 共有カレンダー（`Holidays` / チーム共有 / 共同所有のカレンダー）にユーザーの明示なしで書き込まない

## Token economy

- `--limit` を活用（`reminder list` / `event list` のデフォルト 10）
- 一覧だけで判断できるなら `get` を呼ばない
- `event list` の期間は最小限（「今日」「今週」程度）
- 詳細が必要なリマインダーだけ `get` する
- `reminder list` のデフォルト `--status open` を活かし、完了済みを取らない
