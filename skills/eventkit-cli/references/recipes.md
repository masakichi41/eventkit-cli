# Recipes

SKILL.md の「よく使うコマンド」より詳しい用途別の例。JSON は `--input-json '<json>'` で渡す前提で、JSON だけを示している箇所がある。

## 1. リマインダー追加

ユーザー: 「牛乳買うリマインダー」「○○リストに『資料準備』追加して」

```bash
eventkit reminder create --input-json '{"title": "牛乳を買う", "listTitle": "買い物"}'
```

名前が外れたら `NOT_FOUND` の `details.candidateTitles` に実在するリストが返る。依頼内容に合うものを選んで再実行する。

期限(相対トークンは date-only の期限として解決される):

```json
{"title": "資料準備", "listTitle": "仕事", "dueDate": "tomorrow"}
{"title": "請求書を送る", "listTitle": "仕事", "dueDate": "+3d"}
```

時刻付きの期限は ISO 8601 で渡す(`+Nh` は `dueDate` に使えない):

```json
{"title": "薬を飲む", "listTitle": "Inbox", "dueDate": "2026-05-09T20:00:00+09:00"}
```

優先度(`none` / `low` / `medium` / `high`)とタグ:

```json
{"title": "重要タスク", "listTitle": "仕事", "priority": "high"}
{"title": "牛乳と卵", "listTitle": "買い物", "tags": ["shopping", "home"]}
```

まとめて追加(1-50 件):

```json
{"items": [
  {"title": "卵", "listTitle": "買い物"},
  {"title": "牛乳", "listTitle": "買い物"}
]}
```

- 全件を先に検証し、1 件でも不正なら何も作らない(`details.itemIndex` に該当 index)
- バッチでは重複チェックをしない。既に同じものが無いか気になるときは、先に `reminder list --query` で確かめる
- 保存の途中で失敗したときは `SAVE_FAILED` の `details.createdIds` に作成済みの ID が入る。残りだけを作り直す

出典のある締切の取り込み(ポータルの課題、メールに書かれた締切など):

```bash
eventkit reminder create --if-duplicate skip --dedupe-key src:portal-12345 --input-json '{
  "title": "統計学 第3回レポート",
  "listTitle": "大学",
  "dueDate": "2026-05-15T23:59:00+09:00",
  "notes": "https://portal.example.ac.jp/assignments/12345",
  "alarms": [{"offsetMinutes": -1440}, {"offsetMinutes": -180}]
}'
```

- 同じキーの open なリマインダーがどのリストにあっても、作らずに既存を返す(`"skipped": true`)。タイトルや締切が変わっていても一致する
- 締切が変わっていたら、返ってきた `item.id` に対して `reminder update` で `dueDate` を直す。相対アラームは新しい期限に追従する
- キーは 1 件ずつの作成でだけ使える(バッチ `items` とは併用できない)

## 2. 予定を入れる

ユーザー: 「明日 14 時に田中さんと打ち合わせ」

```bash
eventkit event create --input-json '{
  "title": "田中さんと打ち合わせ",
  "calendarTitle": "仕事",
  "start": "2026-05-09T14:00:00+09:00",
  "end":   "2026-05-09T15:00:00+09:00"
}'
```

今から N 時間後の予定は `+Nh` で書ける。`+Nh` は時刻付きの予定になる:

```json
{"title": "電話", "calendarTitle": "仕事", "start": "+1h", "end": "+2h"}
```

終日予定(`end` は終端の日を含む。単日なら `start` と `end` を同じ日付にする):

```json
{"title": "出張", "calendarTitle": "仕事", "start": "2026-05-12", "end": "2026-05-13"}
```

`start: "tomorrow"` のような日付系トークンは date-only として解決されるので終日予定になる。`start` と `end` の形式が食い違うと `INVALID_ARGUMENT`。

タイムアウトなどで前回の結果が分からないままやり直すとき:

```bash
eventkit event create --if-duplicate skip --input-json '{...前回と同じ内容...}'
```

## 3. 通知(アラーム)

ユーザー: 「会議の 15 分前に通知」「直前と 1 時間前にアラーム」

```json
{
  "title": "会議",
  "calendarTitle": "仕事",
  "start": "2026-05-09T14:00:00+09:00",
  "end":   "2026-05-09T15:00:00+09:00",
  "alarms": [{"offsetMinutes": -15}, {"offsetMinutes": -60}]
}
```

`offsetMinutes` は負の値で「N 分前」。

リマインダーにも同じ形で付けられる。`offsetMinutes` は `dueDate` 基準なので、**`dueDate` を時刻付きにする**:

```json
{
  "title": "レポート提出",
  "listTitle": "大学",
  "dueDate": "2026-05-15T23:59:00+09:00",
  "alarms": [{"offsetMinutes": -1440}, {"offsetMinutes": -180}]
}
```

決まった時刻に通知したいときは `absoluteDate`。date-only の期限とも組み合わせられる:

ユーザー: 「明日の持ち物、前日の 21 時に通知して」

```json
{
  "title": "体操服を持っていく",
  "listTitle": "リマインダー",
  "dueDate": "2026-05-15",
  "alarms": [{"absoluteDate": "2026-05-14T21:00:00+09:00"}]
}
```

アラームだけを変える・消す:

```bash
eventkit reminder update --id <ID> --input-json '{"alarms": [{"offsetMinutes": -60}]}'
eventkit reminder update --id <ID> --input-json '{"alarms": null}'
```

date-only の `dueDate` に `offsetMinutes` を付けると `INVALID_ARGUMENT` になる。`hint` に従って期限を時刻付きにするか、`absoluteDate` に切り替える。

## 4. 場所付きの予定

文字列だけで足りるとき:

```json
{"title": "対面会議", "calendarTitle": "仕事", "start": "...", "end": "...", "location": "渋谷オフィス"}
```

地図に表示したいとき:

```json
{
  "title": "対面会議",
  "calendarTitle": "仕事",
  "start": "2026-05-09T14:00:00+09:00",
  "end":   "2026-05-09T15:00:00+09:00",
  "location": "渋谷オフィス",
  "structuredLocation": {"title": "渋谷オフィス", "latitude": 35.6595, "longitude": 139.7005}
}
```

座標が分からないときは `location` だけで作る。推測の座標は入れない。

## 5. 位置リマインダー(geofence)

ユーザー: 「家に着いたらゴミ出し通知」

```json
{
  "title": "ゴミ出し",
  "listTitle": "Inbox",
  "location": {
    "title": "自宅",
    "latitude": 35.6895,
    "longitude": 139.6917,
    "radius": 100,
    "proximity": "enter"
  }
}
```

`proximity` は `"enter"`(到着時)か `"leave"`(出発時)で必須。座標が不明なら推測せずユーザーに確認する。

## 6. 今日の予定・期間の予定

```bash
eventkit agenda                    # 今日
eventkit agenda --date tomorrow    # 明日
eventkit agenda --date 2026-05-12  # 指定日
eventkit agenda --no-overdue       # 期限切れを省く
```

`--date` が受け付けるのは `today` / `tomorrow` / `YYYY-MM-DD` だけ。`+Nd` などは使えないので、明後日以降は日付で渡す。

応答: `{"ok": true, "date": "...", "range": {...}, "events": [...], "eventCount": N, "dueReminders": [...], "dueReminderCount": N, "overdueReminders": [...], "overdueReminderCount": N}`。各配列は 50 件まで。`*Count` が配列の長さより大きければ切り捨てが起きている。

イベントだけ、または期間を指定するなら `event list`:

```bash
# 今日 1 日(日境界)
eventkit event list --start today --end tomorrow

# 今から 7 日間(終端は 7×24 時間後の同時刻で、日境界ではない)
eventkit event list --start today --end +7d --limit 50

# 月曜 00:00 から翌週月曜 00:00 まで(日境界で区切りたいときは ISO 8601)
eventkit event list --start 2026-05-04T00:00:00+09:00 --end 2026-05-11T00:00:00+09:00 --limit 50

# 過去 30 日(負のトークンはそのまま渡せる)
eventkit event list --start -30d --end today --query 歯医者
```

相対トークンを使うと応答に `resolvedRange` が付くので、CLI がどう解釈したか確かめられる。

## 7. 期限で絞ったリマインダー

```bash
# 今日が期限のもの(--due-end は終端を含まない)
eventkit reminder list --due-start today --due-end tomorrow

# 期限切れ(今日より前)
eventkit reminder list --due-end today

# 5/10 までが期限のもの(5/11 00:00 は含まない)
eventkit reminder list --due-start today --due-end 2026-05-11T00:00:00+09:00
```

期限なしのリマインダーは `--due-start` / `--due-end` を付けると除外される。

## 8. 空き時間検索

```bash
eventkit event find-free-slots \
  --start 2026-05-09T14:00:00+09:00 \
  --end   2026-05-09T17:00:00+09:00 \
  --min-duration 60 \
  --calendar-title 仕事 --calendar-title 個人
```

`--min-duration` は分単位で既定 30。対象カレンダーは `--calendar-id` / `--calendar-title` で絞れて、どちらも繰り返し指定できる(併用時は和集合)。指定しなければ全カレンダーが対象。

## 9. 完了 / 未完了戻し / 削除

```bash
eventkit reminder complete   --id <ID_1> --id <ID_2> --id <ID_3>
eventkit reminder uncomplete --id <ID>
eventkit reminder delete     --id <ID>
eventkit event delete --id <EVENT_ID> --occurrence-date <OCC>
```

`delete` はユーザーの明示的な確認が取れたときだけ実行する。応答の `deletedItem` に削除した内容が入るので、「○○を削除しました」と正確に報告する。

## 10. 繰り返しイベントの単一オカレンス変更

ユーザー: 「明日の定例だけ 15 時に変更」

```bash
# 1. 該当オカレンスの id と occurrenceDate を取る
eventkit event list --start 2026-05-09T00:00:00+09:00 --end 2026-05-10T00:00:00+09:00 --calendar-title 仕事 --query 定例

# 2. そのオカレンスだけ更新する(既定は this)
eventkit event update --id <ID> --occurrence-date <OCC> --input-json '{
  "start": "2026-05-09T15:00:00+09:00",
  "end":   "2026-05-09T16:00:00+09:00"
}'
```

「以降すべて」とユーザーが明示したときだけ `--span future` を付ける。

## 11. 新しいリストを作る

```bash
# source の候補と既存リストを確認する
eventkit reminder-list list --writable-only --include-sources

# 既定の source で作る
eventkit reminder-list create --input-json '{"title": "買い物"}'

# source を指定する(sourceId は上の一覧から取る。推測しない)
eventkit reminder-list create --input-json '{"title": "買い物", "sourceId": "SOURCE_ID"}'
```

カレンダーの作成は未対応。Apple Calendar アプリで作るよう案内する。
