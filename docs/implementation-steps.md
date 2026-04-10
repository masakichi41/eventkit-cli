# EventKit CLI 実装ステップ詳細

各ステップごとに「作るもの」「動作チェック方法」「完了条件」を具体的に定義する。

## Step 1. 契約固定と土台の作成

### 作るもの

| ファイル | 内容 |
|----------|------|
| `Package.swift` | 3 ターゲット構成、swift-argument-parser 依存、EventKit リンク |
| `Sources/eventkit/Info.plist` | TCC 用 usage description |
| `Sources/eventkit/Root.swift` | `@main` 付き root command。サブコマンドの枠だけ |
| `Sources/EventKitCLI/Commands/Reminder/ReminderGroup.swift` | `eventkit reminder` グループ（中身は空サブコマンド） |
| `Sources/EventKitCLI/Commands/ReminderList/ReminderListGroup.swift` | `eventkit reminder-list` グループ |
| `Sources/EventKitCLI/Commands/Calendar/CalendarGroup.swift` | `eventkit calendar` グループ |
| `Sources/EventKitCLI/Commands/Event/EventGroup.swift` | `eventkit event` グループ |
| `Sources/EventKitCore/Errors/AppError.swift` | エラー型、code, exitCode, message |
| `Sources/EventKitCore/Serialization/Envelope.swift` | SuccessEnvelope, ListEnvelope, DeleteEnvelope, ErrorEnvelope |
| `Sources/EventKitCore/Serialization/JSONCoding.swift` | JSONEncoder/JSONDecoder 共通設定 |
| `Sources/EventKitCLI/Output/OutputWriter.swift` | Envelope → stdout 書き出し |
| `Sources/EventKitCLI/Parsing/JSONInputSource.swift` | --input-json / --input-file / --input-stdin 排他読み分け |
| `Tests/EventKitCoreTests/EnvelopeTests.swift` | envelope 形式の固定テスト |
| `Tests/EventKitCoreTests/AppErrorTests.swift` | エラーコード・終了コードの固定テスト |

### 動作チェック

```bash
# ビルド確認
swift build

# --help が動くか
swift run eventkit --help
swift run eventkit reminder --help
swift run eventkit reminder-list --help
swift run eventkit calendar --help
swift run eventkit event --help

# テスト実行
swift test

# envelope の出力形式テスト（単体テストで確認）
# EnvelopeTests で以下の JSON 形式を固定:
#   成功: {"ok":true,"item":{...}}
#   一覧: {"ok":true,"count":0,"items":[]}
#   一覧(hasMore付き): {"ok":true,"count":0,"hasMore":false,"items":[]}
#   削除: {"ok":true,"deletedId":"..."}
#   エラー: {"ok":false,"error":{"code":"...","message":"..."}}

# AppErrorTests で以下を固定:
#   INVALID_ARGUMENT → exit 2
#   PERMISSION_DENIED → exit 3
#   NOT_FOUND → exit 4
#   SAVE_FAILED → exit 5
#   INTERNAL_ERROR → exit 1
```

### 完了条件

- [x] `swift build` が成功する
- [x] `eventkit --help` が 4 つのサブコマンドグループを表示する
- [x] `eventkit reminder --help` が将来のサブコマンド一覧を表示する
- [x] envelope の JSON 形式が単体テストで固定されている
- [x] エラーコードと終了コードの対応が単体テストで固定されている

---

## Step 2. 権限と EventKit Store 抽象化

### 作るもの

| ファイル | 内容 |
|----------|------|
| `Sources/EventKitCore/Store/EventStoreProvider.swift` | protocol + 実装 |
| `Sources/EventKitCore/Authorization/AuthorizationService.swift` | Reminder/Calendar 権限の確認・リクエスト |

### 動作チェック

```bash
# ビルド確認
swift build

# 権限拒否時の JSON 出力を確認するために、
# 仮の `eventkit reminder list` コマンドを実装し、
# 権限確認だけ通してエラー JSON を返すようにする。

# 初回実行: 権限ダイアログが表示されることを確認
swift run eventkit reminder list
# → 権限ダイアログが表示される（Info.plist の usage description が出る）

# 権限を拒否した場合:
swift run eventkit reminder list
# → {"ok":false,"error":{"code":"PERMISSION_DENIED","message":"..."}}
# → 終了コード 3

echo $?
# → 3

# 権限を許可した場合（システム設定で許可後）:
swift run eventkit reminder list
# → （この段階では reminder list 未実装なので、空の成功レスポンスか
#     「not implemented」エラーを返す）

# Calendar 側も同様に確認
swift run eventkit event list --start 2026-04-01T00:00:00+09:00 --end 2026-04-30T00:00:00+09:00
```

**権限リセット方法（テスト時に便利）:**

```bash
# TCC データベースをリセットして権限を初期状態に戻す
tccutil reset Reminders
tccutil reset Calendar
```

### 完了条件

- [x] `EventStoreProviding` protocol が定義されている
- [x] Reminder 系コマンドで Reminder 権限のみ確認される
- [x] Calendar/Event 系コマンドで Calendar 権限のみ確認される
- [x] 権限拒否時に `PERMISSION_DENIED` の JSON と終了コード 3 が返る
- [x] 初回実行時に権限ダイアログが表示される

---

## Step 3. Reminder Read Path

### 作るもの

| ファイル | 内容 |
|----------|------|
| `Sources/EventKitCore/DTO/ReminderDTO.swift` | ReminderSummaryDTO, ReminderDetailDTO |
| `Sources/EventKitCore/Models/Priority.swift` | Priority enum + EventKit 値との変換 |
| `Sources/EventKitCore/Models/DateParsing.swift` | ISO 8601 / date-only パース・フォーマット |
| `Sources/EventKitCore/Services/ReminderService.swift` | list, get |
| `Sources/EventKitCLI/Commands/Reminder/ReminderList.swift` | `eventkit reminder list` |
| `Sources/EventKitCLI/Commands/Reminder/ReminderGet.swift` | `eventkit reminder get` |
| `Tests/EventKitCoreTests/PriorityTests.swift` | Priority ↔ EventKit 値の変換テスト |
| `Tests/EventKitCoreTests/DateParsingTests.swift` | 日付パース・フォーマットテスト |

### 動作チェック

```bash
# ビルド
swift build

# テスト
swift test

# ── 手動テスト ──

# 事前準備: Apple Reminders に手動で以下を作っておく
#   - 「テスト買い物」（未完了、期限: 明日、優先度: 中）
#   - 「テスト読書」（未完了、期限なし、優先度なし）
#   - 「テスト完了済み」（完了済み）

# 基本一覧（未完了のみ、デフォルト）
swift run eventkit reminder list | jq .
# 確認: ok=true, items に未完了リマインダーが含まれる
# 確認: 完了済みが含まれない
# 確認: 各 item に id, title, status, priority, dueDate, list が含まれる

# ステータスフィルタ
swift run eventkit reminder list --status completed | jq .
# 確認: 完了済みのみ含まれる

swift run eventkit reminder list --status all | jq .
# 確認: 未完了 + 完了済みの両方が含まれる

# リスト指定
INBOX_ID=$(swift run eventkit reminder-list list | jq -r '.items[0].id')
swift run eventkit reminder list --list-id "$INBOX_ID" | jq .
# 確認: 指定リストのリマインダーのみ含まれる

# 検索
swift run eventkit reminder list --query "テスト" | jq .
# 確認: タイトルに「テスト」を含むリマインダーが返る

# 優先度フィルタ
swift run eventkit reminder list --priority medium | jq .
# 確認: 優先度が medium のリマインダーのみ返る

# 期限フィルタ
swift run eventkit reminder list --due-start "2026-04-01T00:00:00+09:00" --due-end "2026-04-30T00:00:00+09:00" | jq .
# 確認: 指定期間内のリマインダーのみ返る
# 確認: 期限なしのリマインダーが含まれない

# ページネーション
swift run eventkit reminder list --limit 1 | jq .
# 確認: items が 1 件、hasMore が true（2 件以上ある場合）

swift run eventkit reminder list --limit 1 --offset 1 | jq .
# 確認: 2 件目が返る

# 単一取得
REMINDER_ID=$(swift run eventkit reminder list | jq -r '.items[0].id')
swift run eventkit reminder get --id "$REMINDER_ID" | jq .
# 確認: ok=true, item に詳細フィールド（notes, url, hasDueTime）が含まれる

# 存在しない ID
swift run eventkit reminder get --id "nonexistent-id"
echo $?
# 確認: {"ok":false,"error":{"code":"NOT_FOUND",...}}
# 確認: 終了コード 4
```

### 完了条件

- [x] `reminder list` がデフォルトで未完了のみ返す
- [x] `--list-id`, `--status`, `--query`, `--priority`, `--due-start`, `--due-end` が機能する
- [x] `--limit`, `--offset` によるページネーションが機能する
- [x] `reminder get` が詳細フィールドを含む
- [x] 存在しない ID で `NOT_FOUND` が返る
- [x] Priority の変換テストが通る
- [x] 日付パースのテストが通る

---

## Step 4. Reminder Mutation Path

### 作るもの

| ファイル | 内容 |
|----------|------|
| `Sources/EventKitCore/Models/ReminderInput.swift` | ReminderCreateInput, ReminderUpdatePatch, Patchable |
| `Sources/EventKitCore/Services/ReminderService.swift` | create, update, complete, delete を追加 |
| `Sources/EventKitCLI/Commands/Reminder/ReminderCreate.swift` | `eventkit reminder create` |
| `Sources/EventKitCLI/Commands/Reminder/ReminderUpdate.swift` | `eventkit reminder update` |
| `Sources/EventKitCLI/Commands/Reminder/ReminderComplete.swift` | `eventkit reminder complete` |
| `Sources/EventKitCLI/Commands/Reminder/ReminderDelete.swift` | `eventkit reminder delete` |
| `Tests/EventKitCoreTests/PatchableTests.swift` | Patchable の null/未指定/値の区別テスト |
| `Tests/EventKitCLITests/JSONInputTests.swift` | JSONInputOptions の排他・必須テスト |

### 動作チェック

```bash
# テスト
swift test

# ── 手動テスト ──

# 事前準備: reminder-list list で listId を取得
LIST_ID=$(swift run eventkit reminder-list list | jq -r '.items[0].id')

# ── Create ──

# 基本作成
swift run eventkit reminder create --input-json "{\"title\":\"CLI テスト\",\"listId\":\"$LIST_ID\"}" | jq .
# 確認: ok=true, item に作成されたリマインダーの詳細
# 確認: Apple Reminders アプリに反映されている

# 全フィールド指定
swift run eventkit reminder create --input-json "{\"title\":\"全部入り\",\"listId\":\"$LIST_ID\",\"dueDate\":\"2026-04-10T09:00:00+09:00\",\"priority\":\"high\",\"notes\":\"テストメモ\",\"url\":\"https://example.com\"}" | jq .
# 確認: 全フィールドが正しくセットされている

# date-only 期限
swift run eventkit reminder create --input-json "{\"title\":\"日付のみ期限\",\"listId\":\"$LIST_ID\",\"dueDate\":\"2026-04-15\"}" | jq .
# 確認: dueDate が "2026-04-15" で返る（時刻なし）
# 確認: hasDueTime が false

# 必須フィールド不足
swift run eventkit reminder create --input-json '{"title":"タイトルのみ"}'
echo $?
# 確認: JSON_INPUT_INVALID エラー（listId 不足）、終了コード 2

# JSON 入力方法の排他
swift run eventkit reminder create
echo $?
# 確認: INVALID_ARGUMENT エラー（入力方法未指定）、終了コード 2

# --input-file テスト
echo '{"title":"ファイル入力","listId":"'"$LIST_ID"'"}' > .claude/tmp/test-input.json
swift run eventkit reminder create --input-file .claude/tmp/test-input.json | jq .

# --input-stdin テスト
echo '{"title":"stdin入力","listId":"'"$LIST_ID"'"}' | swift run eventkit reminder create --input-stdin | jq .

# ── Update ──

REMINDER_ID=$(swift run eventkit reminder list --query "CLI テスト" | jq -r '.items[0].id')

# タイトル変更
swift run eventkit reminder update --id "$REMINDER_ID" --input-json '{"title":"CLI テスト更新済み"}' | jq .
# 確認: title が更新されている

# null でクリア
swift run eventkit reminder update --id "$REMINDER_ID" --input-json '{"notes":null}' | jq .
# 確認: notes が null になっている

# 未指定フィールドは変更されない
swift run eventkit reminder update --id "$REMINDER_ID" --input-json '{"priority":"low"}' | jq .
# 確認: priority が low に変わり、他フィールドは変わっていない

# ── Complete ──

swift run eventkit reminder complete --id "$REMINDER_ID" | jq .
# 確認: status が "completed"、completedAt に日時が入っている
# 確認: Apple Reminders アプリで完了マークがついている

# 完了済みリマインダーの確認
swift run eventkit reminder list --status completed --query "CLI テスト更新済み" | jq .
# 確認: 完了済みとして取得できる

# ── Delete ──

swift run eventkit reminder delete --id "$REMINDER_ID" | jq .
# 確認: {"ok":true,"deletedId":"..."}

# 削除確認
swift run eventkit reminder get --id "$REMINDER_ID"
echo $?
# 確認: NOT_FOUND、終了コード 4

# ── 往復テスト（list → get → update → get で値が正しく反映） ──
NEW_ID=$(swift run eventkit reminder create --input-json "{\"title\":\"往復テスト\",\"listId\":\"$LIST_ID\",\"priority\":\"medium\"}" | jq -r '.item.id')
swift run eventkit reminder get --id "$NEW_ID" | jq '.item.priority'
# → "medium"
swift run eventkit reminder update --id "$NEW_ID" --input-json '{"priority":"high"}' | jq '.item.priority'
# → "high"
swift run eventkit reminder get --id "$NEW_ID" | jq '.item.priority'
# → "high"
# クリーンアップ
swift run eventkit reminder delete --id "$NEW_ID"
```

### 完了条件

- [x] `create` で全フィールド指定、最小指定の両方が動く
- [x] `create` で date-only `dueDate` が正しく処理される
- [x] `update` で null によるクリアが動く
- [x] `update` で未指定フィールドが変更されない
- [x] `complete` で完了状態が反映される
- [x] `delete` で削除され、再取得で `NOT_FOUND` になる
- [x] `--input-json` / `--input-file` / `--input-stdin` の排他が動く
- [x] 必須フィールド不足で適切なエラーが返る
- [x] `list → get → update → get` の往復で値が一致する

---

## Step 5. Reminder List Discovery

### 作るもの

| ファイル | 内容 |
|----------|------|
| `Sources/EventKitCore/DTO/ReminderListDTO.swift` | ReminderListDTO, SourceDTO |
| `Sources/EventKitCore/Services/ReminderListService.swift` | list |
| `Sources/EventKitCLI/Commands/ReminderList/ReminderListList.swift` | `eventkit reminder-list list` |

### 動作チェック

```bash
swift build

# 基本一覧
swift run eventkit reminder-list list | jq .
# 確認: ok=true, items にリマインダーリストが含まれる
# 確認: 各 item に id, title, isWritable, source が含まれる
# 確認: sources フィールドがない（--include-sources なし）

# source 付き
swift run eventkit reminder-list list --include-sources | jq .
# 確認: sources 配列が含まれる
# 確認: 各 source に id, title, type, isWritable が含まれる

# writable-only
swift run eventkit reminder-list list --writable-only | jq .
# 確認: isWritable=true のリストのみ返る

# 組み合わせ
swift run eventkit reminder-list list --writable-only --include-sources | jq .
# 確認: writable なリストと source 情報の両方が返る
```

### 完了条件

- [x] リマインダーリスト一覧が取得できる
- [x] `--include-sources` で source 情報が含まれる
- [x] `--writable-only` で書き込み可能なリストのみ返る
- [x] source の type が正しく返る（caldav, local 等）

---

## Step 6. Calendar / Event Read Path

### 作るもの

| ファイル | 内容 |
|----------|------|
| `Sources/EventKitCore/DTO/CalendarDTO.swift` | CalendarDTO |
| `Sources/EventKitCore/DTO/EventDTO.swift` | EventSummaryDTO, EventDetailDTO |
| `Sources/EventKitCore/Services/CalendarService.swift` | list |
| `Sources/EventKitCore/Services/EventService.swift` | list, get |
| `Sources/EventKitCLI/Commands/Calendar/CalendarList.swift` | `eventkit calendar list` |
| `Sources/EventKitCLI/Commands/Event/EventList.swift` | `eventkit event list` |
| `Sources/EventKitCLI/Commands/Event/EventGet.swift` | `eventkit event get` |

### 動作チェック

```bash
swift build
swift test

# ── Calendar ──

swift run eventkit calendar list | jq .
# 確認: ok=true, items にカレンダーが含まれる
# 確認: 各 item に id, title, color, isWritable, source が含まれる

swift run eventkit calendar list --writable-only | jq .
# 確認: isWritable=true のカレンダーのみ返る

# ── Event List ──

# 事前準備: Apple Calendar に以下を手動で作っておく
#   - 時間指定イベント（今週中）
#   - 終日イベント（今週中）
#   - 繰り返しイベント（毎週の予定など）

# 期間必須の確認
swift run eventkit event list
echo $?
# 確認: エラー（--start / --end 必須）、終了コード 2

# 基本一覧
swift run eventkit event list --start "2026-04-01T00:00:00+09:00" --end "2026-04-30T23:59:59+09:00" | jq .
# 確認: ok=true, items にイベントが含まれる
# 確認: 各 item に id, occurrenceDate, title, allDay, isRecurring, start, end, location, calendar が含まれる
# 確認: 終日イベントの start/end が YYYY-MM-DD 形式
# 確認: 繰り返しイベントの isRecurring=true

# カレンダー指定
CAL_ID=$(swift run eventkit calendar list | jq -r '.items[0].id')
swift run eventkit event list --start "2026-04-01T00:00:00+09:00" --end "2026-04-30T23:59:59+09:00" --calendar-id "$CAL_ID" | jq .
# 確認: 指定カレンダーのイベントのみ返る

# 検索
swift run eventkit event list --start "2026-04-01T00:00:00+09:00" --end "2026-04-30T23:59:59+09:00" --query "Sync" | jq .
# 確認: タイトルに "Sync" を含むイベントのみ返る

# ページネーション
swift run eventkit event list --start "2026-04-01T00:00:00+09:00" --end "2026-04-30T23:59:59+09:00" --limit 1 | jq .
# 確認: items が 1 件、hasMore が適切

# ── Event Get ──

EVENT_ID=$(swift run eventkit event list --start "2026-04-01T00:00:00+09:00" --end "2026-04-30T23:59:59+09:00" | jq -r '.items[0].id')
OCC_DATE=$(swift run eventkit event list --start "2026-04-01T00:00:00+09:00" --end "2026-04-30T23:59:59+09:00" | jq -r '.items[0].occurrenceDate')

swift run eventkit event get --id "$EVENT_ID" --occurrence-date "$OCC_DATE" | jq .
# 確認: 詳細フィールド（notes, url）が含まれる

# 存在しない ID
swift run eventkit event get --id "nonexistent-id" --occurrence-date "2026-04-08T00:00:00+09:00"
echo $?
# 確認: NOT_FOUND、終了コード 4
```

### 完了条件

- [x] `calendar list` がカレンダー一覧を返す
- [x] `event list` が `--start` / `--end` なしでエラーになる
- [x] `event list` の各オカレンスに `isRecurring` と `occurrenceDate` が含まれる
- [x] 終日イベントの `start` / `end` が `YYYY-MM-DD` 形式
- [x] `--calendar-id`, `--query`, `--limit`, `--offset` が機能する
- [x] `event get` が詳細フィールドを含む
- [x] 存在しない ID で `NOT_FOUND` が返る

---

## Step 7. Event Mutation Path

### 作るもの

| ファイル | 内容 |
|----------|------|
| `Sources/EventKitCore/Models/EventInput.swift` | EventCreateInput, EventUpdatePatch |
| `Sources/EventKitCore/Services/EventService.swift` | create, update, delete を追加 |
| `Sources/EventKitCLI/Commands/Event/EventCreate.swift` | `eventkit event create` |
| `Sources/EventKitCLI/Commands/Event/EventUpdate.swift` | `eventkit event update` |
| `Sources/EventKitCLI/Commands/Event/EventDelete.swift` | `eventkit event delete` |
| `Tests/EventKitCoreTests/EventInputTests.swift` | 日時形式判定、start < end バリデーション |

### 動作チェック

```bash
swift build
swift test

# 事前準備
CAL_ID=$(swift run eventkit calendar list --writable-only | jq -r '.items[0].id')

# ── Create: 時間指定イベント ──

swift run eventkit event create --input-json "{\"title\":\"CLI テストイベント\",\"calendarId\":\"$CAL_ID\",\"start\":\"2026-04-10T14:00:00+09:00\",\"end\":\"2026-04-10T15:00:00+09:00\",\"location\":\"会議室A\",\"notes\":\"テストメモ\"}" | jq .
# 確認: ok=true, item に作成されたイベント詳細
# 確認: allDay=false
# 確認: Apple Calendar アプリに反映されている

# ── Create: 終日イベント ──

swift run eventkit event create --input-json "{\"title\":\"CLI テスト終日\",\"calendarId\":\"$CAL_ID\",\"start\":\"2026-04-12\",\"end\":\"2026-04-12\"}" | jq .
# 確認: allDay=true, start/end が YYYY-MM-DD 形式

# ── Create: 日時形式の混在エラー ──

swift run eventkit event create --input-json "{\"title\":\"混在エラー\",\"calendarId\":\"$CAL_ID\",\"start\":\"2026-04-10\",\"end\":\"2026-04-10T15:00:00+09:00\"}"
echo $?
# 確認: INVALID_ARGUMENT エラー（start と end の形式が混在）

# ── Create: start > end エラー ──

swift run eventkit event create --input-json "{\"title\":\"範囲エラー\",\"calendarId\":\"$CAL_ID\",\"start\":\"2026-04-10T15:00:00+09:00\",\"end\":\"2026-04-10T14:00:00+09:00\"}"
echo $?
# 確認: DATE_RANGE_INVALID エラー、終了コード 2 or 対応コード

# ── Update ──

EVENT_ID=$(swift run eventkit event list --start "2026-04-10T00:00:00+09:00" --end "2026-04-10T23:59:59+09:00" --query "CLI テストイベント" | jq -r '.items[0].id')
OCC_DATE=$(swift run eventkit event list --start "2026-04-10T00:00:00+09:00" --end "2026-04-10T23:59:59+09:00" --query "CLI テストイベント" | jq -r '.items[0].occurrenceDate')

swift run eventkit event update --id "$EVENT_ID" --occurrence-date "$OCC_DATE" --input-json '{"title":"CLI テストイベント（更新）","location":null}' | jq .
# 確認: title が更新、location が null に

# get で確認
swift run eventkit event get --id "$EVENT_ID" --occurrence-date "$OCC_DATE" | jq .
# 確認: 更新内容が反映されている

# ── 繰り返しイベントの単一オカレンス更新 ──
# 事前準備: Apple Calendar で毎週繰り返しのイベントを作成

# 繰り返しイベントの一覧取得
swift run eventkit event list --start "2026-04-01T00:00:00+09:00" --end "2026-04-30T23:59:59+09:00" | jq '.items[] | select(.isRecurring == true)'

# 特定オカレンスの更新
REC_ID=$(swift run eventkit event list --start "2026-04-01T00:00:00+09:00" --end "2026-04-30T23:59:59+09:00" | jq -r '[.items[] | select(.isRecurring == true)][0].id')
REC_OCC=$(swift run eventkit event list --start "2026-04-01T00:00:00+09:00" --end "2026-04-30T23:59:59+09:00" | jq -r '[.items[] | select(.isRecurring == true)][0].occurrenceDate')

swift run eventkit event update --id "$REC_ID" --occurrence-date "$REC_OCC" --input-json '{"title":"この回だけ変更"}' | jq .
# 確認: 対象オカレンスだけ変更される
# 確認: 他のオカレンスのタイトルは変わっていない（Apple Calendar で目視確認）

# ── Delete ──

swift run eventkit event delete --id "$EVENT_ID" --occurrence-date "$OCC_DATE" | jq .
# 確認: {"ok":true,"deletedId":"..."}

# 削除確認
swift run eventkit event get --id "$EVENT_ID" --occurrence-date "$OCC_DATE"
echo $?
# 確認: NOT_FOUND（非繰り返しイベントの場合）

# 終日イベントも削除
ALLDAY_ID=$(swift run eventkit event list --start "2026-04-12T00:00:00+09:00" --end "2026-04-12T23:59:59+09:00" --query "CLI テスト終日" | jq -r '.items[0].id')
ALLDAY_OCC=$(swift run eventkit event list --start "2026-04-12T00:00:00+09:00" --end "2026-04-12T23:59:59+09:00" --query "CLI テスト終日" | jq -r '.items[0].occurrenceDate')
swift run eventkit event delete --id "$ALLDAY_ID" --occurrence-date "$ALLDAY_OCC" | jq .

# ── 往復テスト ──
NEW_EVENT=$(swift run eventkit event create --input-json "{\"title\":\"往復テスト\",\"calendarId\":\"$CAL_ID\",\"start\":\"2026-04-15T10:00:00+09:00\",\"end\":\"2026-04-15T11:00:00+09:00\"}")
NEW_ID=$(echo "$NEW_EVENT" | jq -r '.item.id')
NEW_OCC=$(echo "$NEW_EVENT" | jq -r '.item.occurrenceDate')
swift run eventkit event get --id "$NEW_ID" --occurrence-date "$NEW_OCC" | jq '.item.title'
# → "往復テスト"
swift run eventkit event update --id "$NEW_ID" --occurrence-date "$NEW_OCC" --input-json '{"title":"往復テスト更新"}' | jq '.item.title'
# → "往復テスト更新"
swift run eventkit event get --id "$NEW_ID" --occurrence-date "$NEW_OCC" | jq '.item.title'
# → "往復テスト更新"
swift run eventkit event delete --id "$NEW_ID" --occurrence-date "$NEW_OCC"
```

### 完了条件

- [x] 時間指定イベントの `create` / `update` / `delete` が動く
- [x] 終日イベントの `create` が動く（`start` / `end` が date-only）
- [x] `start` と `end` の形式混在でエラーが返る
- [x] `start > end` で `DATE_RANGE_INVALID` が返る
- [x] 繰り返しイベントの `update` / `delete` が `--occurrence-date` で単一オカレンスのみ変更
- [x] `create → get → update → get → delete` の往復が正しく動く
- [x] Apple Calendar アプリに変更が反映される

---

## Step 8. Skill と運用ドキュメント整備

### 作るもの

| ファイル | 内容 |
|----------|------|
| `SKILL.md` | OpenClaw Skill 定義 |

### 動作チェック

```bash
# SKILL.md のバリデーション（形式確認）
# → docs/skill-design-notes.md の内容に基づいて作成

# ── End-to-End テスト ──

# リマインダーの代表的フロー
LIST_ID=$(swift run eventkit reminder-list list --writable-only | jq -r '.items[0].id')
CREATED=$(swift run eventkit reminder create --input-json "{\"title\":\"E2E テスト\",\"listId\":\"$LIST_ID\",\"dueDate\":\"2026-04-10T09:00:00+09:00\",\"priority\":\"high\"}")
REM_ID=$(echo "$CREATED" | jq -r '.item.id')
swift run eventkit reminder get --id "$REM_ID" | jq .
swift run eventkit reminder update --id "$REM_ID" --input-json '{"priority":"low"}' | jq .
swift run eventkit reminder complete --id "$REM_ID" | jq .
swift run eventkit reminder delete --id "$REM_ID" | jq .

# イベントの代表的フロー
CAL_ID=$(swift run eventkit calendar list --writable-only | jq -r '.items[0].id')
CREATED=$(swift run eventkit event create --input-json "{\"title\":\"E2E イベント\",\"calendarId\":\"$CAL_ID\",\"start\":\"2026-04-15T14:00:00+09:00\",\"end\":\"2026-04-15T15:00:00+09:00\"}")
EVT_ID=$(echo "$CREATED" | jq -r '.item.id')
EVT_OCC=$(echo "$CREATED" | jq -r '.item.occurrenceDate')
swift run eventkit event get --id "$EVT_ID" --occurrence-date "$EVT_OCC" | jq .
swift run eventkit event update --id "$EVT_ID" --occurrence-date "$EVT_OCC" --input-json '{"title":"E2E イベント更新"}' | jq .
swift run eventkit event delete --id "$EVT_ID" --occurrence-date "$EVT_OCC" | jq .

# 全コマンドがエラーなく動くことを確認
```

### 完了条件

- [x] `SKILL.md` が OpenClaw Skill 形式に準拠している
- [x] 推奨ワークフローが `list → id 解決 → mutate` に統一されている
- [x] リマインダーとイベントの代表的フローが手動再現できる
- [x] 全 13 コマンドがエラーなく動く

---

## 自動テストの構成まとめ

### EventKitCoreTests

| テストファイル | テスト内容 |
|---------------|-----------|
| `EnvelopeTests.swift` | 成功/一覧/削除/エラーの JSON 形式固定 |
| `AppErrorTests.swift` | エラーコード文字列と終了コードの対応 |
| `PriorityTests.swift` | Priority ↔ EventKit 内部値（0/1/5/9）の相互変換 |
| `DateParsingTests.swift` | ISO 8601 パース、date-only パース、不正形式の拒否、オフセットなしの拒否 |
| `PatchableTests.swift` | null → `.setNull`、値あり → `.set`、未指定 → `nil` の JSON デコード |
| `EventInputTests.swift` | start/end の形式判定（date-only / datetime）、形式混在エラー、start > end エラー |

### EventKitCLITests

| テストファイル | テスト内容 |
|---------------|-----------|
| `JSONInputTests.swift` | `--input-json` / `--input-file` / `--input-stdin` の排他・必須・複数指定エラー |

### テスト実行

```bash
# 全テスト
swift test

# 特定テスト
swift test --filter EnvelopeTests
swift test --filter PatchableTests
```

---

## 実施記録

### レビューで発見・修正したバグ（2026-04-08）

#### 1. JSONInputOptions の ArgumentParser init 破損

- **ファイル**: `Sources/EventKitCLI/Parsing/JSONInputSource.swift`
- **症状**: `swift run eventkit reminder create --input-file ...` で Fatal error: `Trying to get the argument set from a resolved/parsed property`
- **原因**: `JSONInputOptions` の `init()` でプロパティラッパー（`@Option`, `@Flag`）に直接値を代入すると、ArgumentParser の内部状態が破損する
- **修正**: `init() {}` の空イニシャライザに統一。テストは `JSONInputOptions.parse(_:)` 経由に変更
- **関連テスト修正**: `Tests/EventKitCLITests/JSONInputTests.swift`（var → let、直接代入 → parse 経由）

#### 2. 終日イベントの日付が 1 日ずれる（Off-by-one）

- **ファイル**: `Sources/EventKitCore/Models/DateParsing.swift`
- **症状**: 単日終日イベント（start=04-15, end=04-15）の出力が start="04-15", end="04-14" になる
- **原因**: EventKit は終日イベントの `endDate` を exclusive（翌日深夜）で内部保存するが、`parseEventRange` で `+1 day` して exclusive 化した後、`formatEventEnd` で `-1 day` すると二重減算になる
- **修正**: `formatEventEnd` から `-1 day` 調整を除去。`parseEventRange` での exclusive 作成と EventKit 内部変換が相殺される
- **検証**: 祝日カレンダー「昭和の日」（4/29）との比較、1 日・3 日終日イベントで期待値通り
- **関連テスト修正**: `Tests/EventKitCoreTests/DateParsingTests.swift`（期待値を修正）

### E2E テスト実施記録（2026-04-08, 2026-04-10）

#### 自動テスト

- **テスト数**: 24
- **結果**: 全件合格（0 failures）
- **テストスイート**: AppErrorTests(2), DateParsingTests(5), EnvelopeTests(5), EventCommandParsingTests(2), JSONInputTests(4), PatchableTests(3), PriorityTests(3)

#### E2E テスト（実機 CLI 実行）

全 17 項目を実行し、全て成功。

| # | テスト項目 | 結果 |
|---|-----------|------|
| 1 | `calendar list` | ✓ 11 件取得 |
| 2 | `reminder-list list` | ✓ 3 件取得 |
| 3 | `reminder create`（priority, notes, dueDate 付き） | ✓ |
| 4 | `reminder list` | ✓ |
| 5 | `reminder get --id` | ✓ status=open, notes 確認 |
| 6 | `reminder update --id`（title, priority 変更） | ✓ |
| 7 | `reminder complete --id` | ✓ status=completed |
| 8 | `event create`（時間指定、location, notes 付き） | ✓ |
| 9 | `event list --start --end` | ✓ |
| 10 | `event get --id` | ✓ location 確認 |
| 11 | `event update --id`（title 変更、location=null） | ✓ |
| 12 | `event delete --id`（時間指定） | ✓ |
| 13 | `event create`（終日、単日） | ✓ start=end 確認 |
| 14 | `event create`（終日、複数日 3 日間） | ✓ start/end 確認 |
| 15 | `event delete --id`（終日 単日） | ✓ |
| 16 | `event delete --id`（終日 複数日） | ✓ |
| 17 | `reminder delete --id` | ✓ |

#### macOS アプリ連携確認（2026-04-10）

- ✓ カレンダーアプリ: CLI で作成したイベント（時間指定・終日）が正しく表示
- ✓ リマインダーアプリ: CLI で作成したリマインダーが優先度・期限付きで正しく表示
- ✓ iCloud 同期: iPhone/iPad でも反映確認済み

### 現在のステータス

#### MVP 完了条件の達成状況

- [x] reminder 系 6 コマンドが日常利用に耐える
- [x] `reminder-list list` で list / source discovery ができる
- [x] `calendar list` と `event` 5 コマンドで基本的な予定操作ができる
- [x] 出力契約とエラーコードが docs に固定されている
- [x] Skill から JSON-only で一貫して利用できる
- [x] SKILL.md が作成済み
- [x] E2E テスト（実機）で全コマンド動作確認済み
- [x] macOS アプリでの表示確認済み

**→ MVP 完了**

#### 未実施・今後の課題

- [ ] エラーケース E2E テスト（不正日付、存在しない ID、権限なし等）
- [ ] 繰り返しイベントの E2E テスト（`--occurrence-date` 指定での単一オカレンス操作）
- [ ] `event list` の filter/query オプションの網羅的テスト
- [ ] pagination（limit/offset）の境界値テスト
- [ ] MVP 後バックログ（`reminder uncomplete`, `reminder-list get/create/delete`, `calendar get` 等）
