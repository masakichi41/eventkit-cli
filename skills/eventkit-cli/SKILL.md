---
name: eventkit-cli
description: "Use the eventkit CLI to manage Apple Reminders and Apple Calendar events on macOS: add, list, update, complete, delete, daily agenda, free time slots."
allowed-tools: "Bash(eventkit *)"
compatibility: "macOS 13+. Requires the eventkit binary on PATH (brew install masakichi41/tap/eventkit-cli) and Calendars / Reminders access granted to eventkit."
metadata: {"openclaw": {"emoji": "📅", "homepage": "https://github.com/masakichi41/eventkit-cli", "os": ["darwin"], "requires": {"bins": ["eventkit"]}, "install": [{"id": "brew", "kind": "brew", "formula": "masakichi41/tap/eventkit-cli", "bins": ["eventkit"], "label": "Install eventkit (Homebrew)"}]}}
---

# eventkit-cli

`eventkit` は macOS の EventKit を介して Apple Reminders と Apple Calendar を操作する JSON-only の CLI である。
出力は常に `{"ok": true, ...}` か `{"ok": false, "error": {...}}` の envelope で返る。
作成は名前(`listTitle` / `calendarTitle`)で指定できるが、変更系(update / complete / delete)は必ず ID 指定。ID を推測で作らない。

詳細は次の参照ファイルにある。必要になったときだけ読む。

- [references/recipes.md](references/recipes.md): 用途別の具体例(アラーム、締切の取り込み、場所、geofence、繰り返しイベント、リスト作成など)
- [references/field-reference.md](references/field-reference.md): 日時と相対トークン、名前指定、重複ガード(`--dedupe-key` を含む)、update の挙動、各フィールドと各コマンドのオプション
- [references/errors.md](references/errors.md): エラーコード一覧、`details` のキー、権限エラーとサンドボックスへの対処

## When to use

ユーザーが日本語/英語のいずれで話しかけても、以下に該当するときに使う。

| ユーザー指示の例 | 使うコマンド |
|---|---|
| 「明日 14 時に会議」「30 分の打ち合わせ予定」 | `event create` |
| 「会議の 15 分前に通知」 | `event create` / `update` に `alarms` |
| 「牛乳買う」「○○リストに追加」「金曜が〆切」 | `reminder create`(期限は `dueDate`) |
| 「締切の 1 日前と 3 時間前に通知」「前日 21 時に通知」 | `reminder create` / `update` に `alarms` |
| 「自宅に着いたら○○」 | `reminder create` に `location`(geofence) |
| 「今日の予定は」「今日やることまとめて」 | `agenda` |
| 「今週の予定」「○月○日の予定」 | `event list` |
| 「14-17 時で 1 時間空き」 | `event find-free-slots` |
| 「未完了タスク」「○○リストの中身」 | `reminder list` |
| 「会議を 15 時に変更」「期限を明日に」 | `event update` / `reminder update` |
| 「これ済み」「やっぱり未完了に戻して」 | `reminder complete` / `uncomplete` |
| 「予定キャンセル」「タスク削除」 | `event delete` / `reminder delete`(ユーザー確認後) |
| 「リスト作って」「リスト一覧」「カレンダー一覧」 | `reminder-list create` / `reminder-list list` / `calendar list` |

## When NOT to use

- 人間向けの整形済みテキスト出力が欲しいとき(JSON のみ)
- イベントの繰り返しルールの作成・変更(読み取りは可)
- リマインダーの繰り返しルール
- Apple Reminders アプリの「本物のタグ」との連動(このタグは `notes` 内 `#xxx` の疑似実装)
- イベントの参加者(attendees)管理、カレンダーの新規作成

## 前提と権限

- macOS 13 以降。`eventkit` が PATH 上にあること
- Calendars / Reminders の権限は、起動元のアプリではなく **eventkit 自身に付与される**。一度許可すれば、どのターミナルやエージェントから実行しても使える。初回は macOS のダイアログで許可する
- 権限の状態は `eventkit auth status` で確認できる(ダイアログは出ない。使えるのは `fullAccess` のときだけ)
- `PERMISSION_DENIED`(exit 3)が返ったら、**再試行を繰り返さない**。`error.hint` の内容をそのままユーザーに伝えて、許可してもらうのを待つ。`details.status` が `sandboxBlocked` のときは、Claude Code のサンドボックスが EventKit への接続を止めている。[references/errors.md](references/errors.md) の「権限エラー」に従ってユーザーに設定を案内する

## 基本ルール

- 成功: `{"ok": true, "item": {...}}`、一覧は `{"ok": true, "items": [...], "count": N, "hasMore": B}`、削除は `{"ok": true, "deletedId": "...", "deletedItem": {...}}`
- 失敗: `{"ok": false, "error": {"code", "message", "hint", "details"}}`。引数の誤りも含めてすべてこの形で返る
- **エラー時はまず `hint` と `details`(`field` / `candidateIds` / `candidateTitles` / `missingIds` など)を読んで自己修正する。同じ入力を盲目的にリトライしない**
- `create` / `update` の入力は `--input-json '<json>'` / `--input-file <path>` / `--input-stdin` のどれか 1 つ
- update の JSON は「未指定 = 変更しない、`null` = クリア、配列 = 全置換」。`title` は `null` にできない

## 日時の指定

- 時刻付きはオフセット必須の ISO 8601(`2026-05-09T14:00:00+09:00`)。日付のみ `YYYY-MM-DD` は終日イベントと date-only の期限で使う
- 相対トークンは CLI がマシンの現在時刻から解決する。自前で日付を計算するより確実
  - `today` / `tomorrow` / `yesterday`: ローカルの日境界(00:00)
  - `+Nd` / `-Nd`: 時刻の文脈では **現在時刻 ± N×24 時間**(日境界ではない)。date-only の文脈(reminder の `dueDate`、終日イベント)では N 日後の日付
  - `+Nh` / `-Nh`: 現在時刻 ± N 時間。date-only の文脈では使えない
- 日境界ちょうどで区切りたいときは `today` / `tomorrow` か、00:00 の ISO 8601 を使う
- 負のトークンは `--start -30d` と `--start=-30d` のどちらでも渡せる
- 詳細(イベントの `start` / `end` の形式、`--due-end` が終端を含まないことなど)は [references/field-reference.md](references/field-reference.md) の「日時」

## Mandatory flow

ID は短期間しか有効でない。古い ID を使い回さない。**名前で足りる操作は discovery を省いて 1 回で済ませ、ID が要る操作(update / complete / delete)だけ直前の `list` で ID を取る。**

### Reminder

1. 追加: `reminder create` に `listTitle`(または `listId`)。名前が外れたら `NOT_FOUND` の `details.candidateTitles` から選び直す
2. 探索: `eventkit reminder list [--list-title <name>] [--query "..."] [--tag <tag>] [--status open|completed|all]`
3. 詳細が要るときだけ: `eventkit reminder get --id <ID>`
4. 変更: `eventkit reminder {update|complete|uncomplete|delete} --id <ID>`

### Event

1. 追加: `event create` に `calendarTitle`(または `calendarId`)
2. 探索(更新・削除の前は必須): `eventkit event list --start <ISO|相対> --end <ISO|相対> [--calendar-title <name>] [--query "..."]`
3. 詳細が要るときだけ: `eventkit event get --id <ID> --occurrence-date <OCC>`
4. 変更: `eventkit event {update|delete} --id <ID> --occurrence-date <OCC>`

`event list` の各要素の `id` と `occurrenceDate` を組で渡す。繰り返しイベントでは `--occurrence-date` が必須で、非繰り返しでは無視されるので、常に渡せば分岐が要らない。既定は指定オカレンスのみの変更で、「以降すべて」とユーザーが明示したときだけ `--span future`。

## 追加先の選び方

ユーザーがリスト名・カレンダー名を言わなくても、**先頭のリストを機械的に選ばない**。

1. ユーザーが名前を言った → それを `listTitle` / `calendarTitle` に渡す
2. 依頼の内容から推定できる(「牛乳」→ 買い物 / Shopping、「定例」→ 仕事 / Work、「歯医者」→ 個人 / Personal)→ その名前を渡し、外れたら候補一覧から意味の近いものを選んで再実行する
3. 見当がつかない → `reminder-list list --writable-only` / `calendar list --writable-only` を見て、Inbox / リマインダー / Reminders / Personal / 個人 などの汎用のものを選ぶ。書き込み可能なものが 1 つならそれを使う
4. それでも決められない → 候補をユーザーに見せて確認する

`isWritable: true` でも、Holidays や共有・チームのカレンダーにはユーザーの明示なしで書き込まない。

## よく使うコマンド

```bash
# リマインダー追加(期限は相対トークン可。相対の dueDate は date-only になる)
eventkit reminder create --input-json '{"title": "牛乳を買う", "listTitle": "買い物", "dueDate": "tomorrow"}'

# まとめて追加(1-50 件。全件検証してから作成。バッチでは重複チェックをしない)
eventkit reminder create --input-json '{"items": [{"title": "卵", "listTitle": "買い物"}, {"title": "パン", "listTitle": "買い物"}]}'

# 予定を入れる(start と end は同じ形式にそろえる)
eventkit event create --input-json '{"title": "田中さんと打ち合わせ", "calendarTitle": "仕事", "start": "2026-05-09T14:00:00+09:00", "end": "2026-05-09T15:00:00+09:00"}'

# 1 時間後から 1 時間の予定(+Nh は時刻付きの予定になる)
eventkit event create --input-json '{"title": "電話", "calendarTitle": "仕事", "start": "+1h", "end": "+2h"}'

# 今日の予定とやること(イベント + 期限到来 + 期限切れリマインダー)
eventkit agenda                  # --date は today / tomorrow / YYYY-MM-DD のみ
eventkit agenda --date tomorrow

# 期間のイベント一覧
eventkit event list --start today --end tomorrow --calendar-title 仕事
eventkit event list --start 2026-05-04T00:00:00+09:00 --end 2026-05-11T00:00:00+09:00 --limit 50

# 今日が期限のリマインダー(--due-end は終端を含まない)
eventkit reminder list --due-start today --due-end tomorrow

# 空き時間(--min-duration は分、既定 30。--calendar-id / --calendar-title は繰り返し指定可)
eventkit event find-free-slots --start 2026-05-09T14:00:00+09:00 --end 2026-05-09T17:00:00+09:00 --min-duration 60

# 締切の 1 日前と 3 時間前に通知(offsetMinutes は時刻付きの dueDate が必要)
eventkit reminder create --input-json '{"title": "レポート提出", "listTitle": "大学", "dueDate": "2026-05-15T23:59:00+09:00", "alarms": [{"offsetMinutes": -1440}, {"offsetMinutes": -180}]}'

# 完了(複数 ID 可。1 つでも無効なら何も変わらず details.missingIds が返る)
eventkit reminder complete --id <ID_1> --id <ID_2>

# 削除(ユーザーの確認後のみ。応答の deletedItem で何を消したか報告する)
eventkit event delete --id <EVENT_ID> --occurrence-date <OCC>
```

結果が分からないまま create をやり直すときは `--if-duplicate skip` を付けて二重作成を防ぐ(単一作成のみ。バッチ `items` とは併用できない)。

ポータルの課題やメールなど出典の ID があるものは、`--dedupe-key src:<出典ID>` も付ける。重複の判定がタイトルと期限ではなくこのキーになるので、タイトルの表記や締切が変わっても二重に作らない。キーは `notes` に自動で書き込まれる(詳細は [references/field-reference.md](references/field-reference.md) の「重複ガード」)。

## Don't do

- ユーザーの確認なしに `delete` しない(確認の要否をホスト側の指示が別に定めているときは、そちらに従う)
- 対象が曖昧なまま `update` / `delete` しない(先に `list` / `get` で確定する)
- 古い ID を使い回さない。座標・ID・`sourceId` を推測で作らない
- `event list` で 1 か月を超える期間を一度に取らない
- 書き込み先を機械的に先頭から選ばない。共有カレンダーに無断で書き込まない
- `PERMISSION_DENIED` を再試行で解決しようとしない
- エラーや結果不明を確かめずに同じ入力で create をやり直さない(`--if-duplicate skip` を使う)

## Token economy

- 「今日の予定 + やること」は `agenda` 1 回で取る
- 追加先が名前で分かるなら `listTitle` / `calendarTitle` で 1 回にする
- 複数追加は `items`、複数完了は `--id` の繰り返しで 1 回にまとめる
- `reminder list` / `event list` の既定 `--limit` は 10。必要なときだけ上げる
- 一覧で判断できるなら `get` を呼ばない。`reminder list` の既定 `--status open` を活かす
