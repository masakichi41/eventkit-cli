# Field reference

## 日時

### 形式

- 時刻付き: `2026-05-09T14:00:00+09:00`。オフセットは必須で、無いと `INVALID_ARGUMENT`
- 日付のみ: `2026-05-09`。終日イベントの `start` / `end`、reminder の date-only の `dueDate`、終日イベントの `--occurrence-date` で使う
- 出力はシステムのローカルタイムゾーンのオフセット付きで返る。`get` の出力をそのまま `update` に渡しても時刻はずれない

### 相対トークン

大文字小文字は区別しない。

| トークン | 時刻の文脈 | date-only の文脈 |
|---|---|---|
| `today` / `tomorrow` / `yesterday` | その日のローカル 00:00 | その日付 |
| `+Nd` / `-Nd` | 現在時刻 ± N×24 時間 | 今日から N 日後 / 前の日付 |
| `+Nh` / `-Nh` | 現在時刻 ± N 時間 | 使えない(`INVALID_ARGUMENT`) |

- 時刻の文脈: `event list` / `event find-free-slots` の `--start` / `--end`、`reminder list` の `--due-start` / `--due-end`、アラームの `absoluteDate`
- date-only の文脈: reminder の `dueDate`(相対トークンは常に date-only の期限になる)、終日イベントの `start` / `end`
- `+Nd` は時刻の文脈では日境界にならない。`--start today --end +7d` の終端は「7×24 時間後の現在時刻」。日境界で区切るなら `today` / `tomorrow` か 00:00 の ISO 8601 を使う
- 負のトークンは `--start -30d` でも `--start=-30d` でも渡せる
- `agenda --date` は相対トークンを受け付けない。使えるのは `today` / `tomorrow` / `YYYY-MM-DD` だけ
- 相対トークンを使った list 系の応答には、解決後の絶対時刻 `resolvedRange` が付く

### イベントの start / end

- `start` と `end` は同じ形式にそろえる。日付のみなら終日、時刻付きなら時間指定
- `today` / `tomorrow` / `yesterday` / `+Nd` は date-only に解決されるので終日イベントになる
- `+Nh` / `-Nh` は時刻付きに解決されるので時間指定イベントになる(例: `"start": "+1h", "end": "+2h"`)
- 解決後の形式が食い違う組み合わせ(`"start": "tomorrow", "end": "+30h"` など)は `INVALID_ARGUMENT`
- 終日イベントの `end` は終端の日を含む。単日なら `start` と `end` を同じ日付にする
- `start` が `end` 以降だと `DATE_RANGE_INVALID`

### 範囲の端

- `reminder list --due-start` は始端を含み、`--due-end` は終端を含まない。`--due-start today --due-end tomorrow` は今日が期限のものだけを返す
- date-only の `dueDate` はその日の 00:00 として比較される
- `--due-start` / `--due-end` を付けると、期限なしのリマインダーは除外される
- `agenda` の範囲は対象日の 00:00 から翌日 00:00 まで(終端を含まない)

## 追加先と絞り込みの指定

- `listId` / `calendarId`: ID で指定する
- `listTitle` / `calendarTitle`: 書き込み可能なリスト / カレンダーを名前で指定する。大文字小文字を無視した完全一致(前後の空白は無視)
- ID と名前は排他で、両方渡すと `INVALID_ARGUMENT`。create ではどちらか一方が必須
- 名前が見つからない → `NOT_FOUND`。書き込み先で同名が複数 → `INVALID_ARGUMENT`。どちらも `details.candidateIds` / `candidateTitles`(同じ index が対応する)に候補が入るので、そこから選んで再実行する
- `--list-id` / `--calendar-id` に存在しない ID や用途違いの ID(リストの ID をカレンダーに渡すなど)を渡すと `NOT_FOUND`
- list 系のフィルタ `--list-title` / `--calendar-title` は繰り返し指定でき、同名が複数あれば全部マッチする。ID 指定と併用すると和集合になる

## 重複ガード(create)

- `reminder create` / `event create` は重複の疑いを検出すると、作成はしたうえで応答に `"warning": {"code": "DUPLICATE_SUSPECTED", "duplicateOf": "<既存ID>", "message": "..."}` を付ける
  - reminder: 同じリスト内の open で、title(前後空白と大文字小文字を無視)と `dueDate` が同じ
  - event: 同じカレンダーで、title と `start` / `end` が同じ
- `--if-duplicate skip` を付けると、重複があれば作成せず既存アイテムを `"skipped": true` 付きで返す(exit 0)。**結果不明のままやり直すときはこれを付ける**
- reminder のバッチ作成(`items`)では重複チェックをしない。`--if-duplicate skip` / `--dedupe-key` とバッチの併用は `INVALID_ARGUMENT`

### 出典キー(`--dedupe-key`)

ポータルの課題やメールなど、出典の ID で同一性を決めたいときに使う。

```bash
eventkit reminder create --if-duplicate skip --dedupe-key src:portal-12345 --input-json '{...}'
```

- 重複の判定が「title + 期限(event は start / end)」から「`notes` にキーを持つか」に切り替わる。タイトルの表記ゆれや締切の変更があっても同じものとみなす
  - reminder: **すべてのリスト**の open なリマインダーが対象
  - event: **すべてのカレンダー**で、新しい `start` の前後 1 年以内に始まるイベントが対象
- キーは `notes` 中の空白区切りのトークンとして完全一致(大文字小文字を区別)で探す。`src:portal-1` は `src:portal-12` に一致しない
- 作成するアイテムの `notes` にはキーが自動で追記される(`notes` に既にあれば追記しない)。`tags` はその後ろに付く
- キーに空白と `#` は使えない(`INVALID_ARGUMENT`)。`src:<出典>-<ID>` のような形を推奨
- `update` で `notes` を書き換えるときは、キーの行を残す。消すと次回の取り込みで重複を検出できない
- キーで既存のものを探すだけなら `reminder list --query src:portal-12345 --status all`

## update の挙動

- 未指定のフィールドは変更しない
- `null` はクリア。ただし `title` は `null` にできない(`INVALID_ARGUMENT`)。`listId` / `listTitle`、`calendarId` / `calendarTitle` も `null` にできない
- 配列は全置換
- 完了状態は `update` では変えない。`reminder complete` / `reminder uncomplete` を使う

## Reminder のフィールド

| フィールド | 内容 |
|---|---|
| `title` | 必須(create) |
| `listId` / `listTitle` | 追加先・移動先 |
| `dueDate` | `YYYY-MM-DD`(date-only)/ ISO 8601(時刻付き)/ 相対トークン(date-only) |
| `notes` | 自由テキスト |
| `url` | URL 文字列 |
| `priority` | `"none"` / `"low"` / `"medium"` / `"high"` |
| `tags` | `["shopping", "home"]`。`notes` 末尾に `#shopping #home` として保存される。update で `[]` か `null` を渡すと全削除 |
| `location` | geofence。`{"title", "latitude", "longitude", "radius", "proximity": "enter" \| "leave"}`。`proximity` は必須。update で `null` を渡すと削除 |
| `alarms` | 時刻の通知。下の「アラーム」を参照 |

`reminder list --tag shopping --tag home` は AND マッチ。`#` は付けない。

## アラーム

reminder と event の `alarms` は同じ形をとる。各要素は次のどちらか一方だけを持つ(両方・どちらも無しは `INVALID_ARGUMENT`、`details.field` は `alarms[N]`)。

| 形 | 意味 |
|---|---|
| `{"offsetMinutes": -180}` | 相対。event は `start`、reminder は `dueDate` から N 分。負の値が「N 分前」 |
| `{"absoluteDate": "2026-05-14T21:00:00+09:00"}` | 絶対時刻。オフセット付き ISO 8601。時刻の文脈の相対トークン(`+2h` など)も使える |

- reminder の `offsetMinutes` には**時刻付きの `dueDate` が必要**。date-only や期限なしだと `INVALID_ARGUMENT`(`details.field: "alarms"`)。date-only の期限で通知したいときは `absoluteDate` を使う
- 相対アラームは期限に追従する。`dueDate` を変えると通知時刻も動く。`absoluteDate` は動かない
- update で `dueDate` を date-only か `null` にするとき、相対アラームが残っていると `INVALID_ARGUMENT`。`"alarms": null` も一緒に渡すか、`absoluteDate` に置き換える
- update の `alarms` は時刻のアラームを全置換する。`[]` か `null` で全削除。reminder の geofence(`location`)には影響しない
- Reminders アプリで期限時刻を付けたリマインダーは、期限ちょうどの通知を `absoluteDate` のアラームとして持っている。`alarms` を渡すとこれも置き換わる
- 出力の `alarms` の並び順は入力順とは限らない

## Event のフィールド

| フィールド | 内容 |
|---|---|
| `title` | 必須(create) |
| `calendarId` / `calendarTitle` | 追加先・移動先 |
| `start` / `end` | 必須(create)。上の「イベントの start / end」を参照 |
| `notes` / `url` | 自由テキスト / URL |
| `location` | 文字列。Apple Calendar に自由テキストで表示される |
| `structuredLocation` | `{"title", "latitude", "longitude", "radius"?}`。地図表示される。update で `null` を渡すと削除 |
| `alarms` | `[{"offsetMinutes": -15}]` / `[{"absoluteDate": "..."}]`。上の「アラーム」を参照 |

繰り返しルール(`recurrence`)は読み取りのみ。

## コマンドのオプション

### reminder list

`--list-id` / `--list-title`(繰り返し可)、`--status open|completed|all`(既定 `open`)、`--query`(title / notes / URL の部分一致)、`--priority`(繰り返し可)、`--tag`(繰り返し可、AND)、`--due-start` / `--due-end`、`--limit`(既定 10)、`--offset`。並びは `dueDate` 昇順で、期限なしは末尾。

### event list

`--start` / `--end`(必須)、`--calendar-id` / `--calendar-title`(繰り返し可)、`--query`(title / notes / location の部分一致)、`--limit`(既定 10)、`--offset`。並びは `start` 昇順。

### event find-free-slots

`--start` / `--end`(必須)、`--calendar-id` / `--calendar-title`(繰り返し可、和集合)、`--min-duration`(分、既定 30)。応答は `items: [{"start", "end", "durationMinutes"}]`。

### agenda

`--date today|tomorrow|YYYY-MM-DD`(既定 `today`)、`--calendar-id`(繰り返し可)、`--list-id`(繰り返し可)、`--no-overdue`。

### reminder-list list / calendar list

`--writable-only`。`reminder-list list` は `--include-sources` で source 一覧も返す。どちらも全件を返す(`--limit` なし)。

### event get / update / delete

`--id`、`--occurrence-date`(繰り返しイベントでは必須)。`update` / `delete` は `--span this|future`(既定 `this`)。

### reminder complete / uncomplete

`--id` を繰り返し指定できる。1 つでも無効な ID があれば何も変更されず、`details.missingIds` が返る。
