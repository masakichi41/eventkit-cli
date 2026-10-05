# EventKit CLI 実装計画

## 前提

- 対応 OS は `macOS 13+`
- 当面の実装スコープは 13 コマンドの MVP とする
- MVP の優先順位は `Reminders -> Reminder Lists -> Calendar/Event`
- CLI は JSON-only
- 変更系は ID 指定前提
- `create` / `update` は JSON-only
- free slot 検索は MVP から外す

## 実装ステップ

### Step 1. 契約固定と土台の作成

目的:
CLI 契約、出力 envelope、エラーコード、パッケージ構成を固定する。

作業:

- SwiftPM executable package を作成する
- `swift-argument-parser` を導入する
- `EventKitCore` / `EventKitCLI` / `eventkit` の 3 ターゲットを作る
- 共通エラー型と終了コード変換を定義する
- JSON encoder / decoder の共通設定を作る
- Info.plist 埋め込みと usage description の導線を作る

完了条件:

- `eventkit --help` 相当が動く
- root command と各サブコマンドの枠が存在する
- 成功 / 失敗 envelope を単体テストで固定できている

### Step 2. 権限と EventKit Store 抽象化

目的:
Reminder / Calendar のどちらにも使える共通基盤を先に作る。

作業:

- `EKEventStore` への薄いラッパーを作る
- Reminder 権限、Calendar 権限の確認 API を分ける
- callback ベース API を `async/await` 化する
- `PERMISSION_DENIED` への正規化を実装する

完了条件:

- Reminder 系コマンド実行前に reminder 権限だけ確認される
- Calendar/Event 系コマンド実行前に calendar 権限だけ確認される
- 権限拒否時の JSON と終了コードが固定されている

### Step 3. Reminder Read Path

目的:
AI が ID 解決できる read API を先に完成させる。

作業:

- `reminder list`
- `reminder get`
- `ReminderSummaryDTO` / `ReminderDetailDTO`
- filter 条件の実装
- `status` デフォルト `open` の実装

完了条件:

- title / notes / url を対象とした `--query` が機能する
- `--list-id` / `--status` / `--due-start` / `--due-end` が機能する
- `get` の結果に update に必要な主要フィールドが揃っている

### Step 4. Reminder Mutation Path

目的:
日常運用に必要な reminder 基本 CRUD を完成させる。

作業:

- `reminder create`
- `reminder update`
- `reminder complete`
- `reminder delete`
- `ReminderCreateInput` / `ReminderUpdatePatch`
- `null` と未指定の差分適用

完了条件:

- `list -> get -> update -> get` の往復で値が正しく反映される
- `complete` の状態変化が `list` / `get` に反映される
- 存在しない ID で `NOT_FOUND` が返る

### Step 5. Reminder List Discovery

目的:
Reminder の配置先 list と source 情報を AI が把握できるようにする。

作業:

- `reminder-list list`
- `ReminderListDTO` / `SourceDTO`
- `--include-sources` による source discovery
- `--writable-only` による絞り込み

完了条件:

- list 一覧から source 情報を辿れる
- `--include-sources` で後続の `reminder-list create` に必要な source 候補を取得できる
- `--writable-only` が機能する

### Step 6. Calendar / Event Read Path

目的:
Reminder で固めた設計を Calendar 側へ横展開する。

作業:

- `calendar list`
- `event list`
- `event get`
- `CalendarDTO` / `EventSummaryDTO` / `EventDetailDTO`
- `event list` の期間必須制約
- DTO に `isRecurring` / `occurrenceDate` フィールドを含める

完了条件:

- `event list` が `--start` / `--end` なしでは失敗する
- `calendar list` と `event` の DTO が reminder 系と同じ envelope で返る
- `--calendar-id` / `--query` による絞り込みが機能する
- 繰り返しイベントの各オカレンスが `isRecurring: true` と `occurrenceDate` を含む

### Step 7. Event Mutation Path

目的:
Calendar 側の MVP CRUD を完成させる。

作業:

- `event create`
- `event update`（`--occurrence-date` 対応含む）
- `event delete`（`--occurrence-date` 対応含む）
- `EventCreateInput` / `EventUpdatePatch`
- `start < end` バリデーション
- 繰り返しイベントの mutation は `.thisEvent` span 固定

完了条件:

- `create -> get -> update -> get -> delete` が一通り動く
- `allDay` / `location` / `notes` / `url` の基本フィールドが保存できる
- 不正な日時範囲で `DATE_RANGE_INVALID` が返る
- 繰り返しイベントの `update` / `delete` が `--occurrence-date` 必須で、単一オカレンスのみ変更される

### Step 8. Skill と運用ドキュメント整備

目的:
OpenClaw から迷いなく使える状態にする。

作業:

- `SKILL.md` を作成する
- 推奨呼び出しパターンを `list -> id解決 -> mutate` に固定する（イベントでは `id` + `occurrenceDate` の組で対象を特定）
- docs の example command と example JSON を整理する
- 実マシンで end-to-end の手動確認を行う

完了条件:

- Skill の description だけで呼び出し方が伝わる
- 主要コマンドに JSON の利用例が揃っている
- reminder と event の代表的フローを手動再現できる

## テスト観点

### 自動テスト

- 引数不足
- `--input-json` / `--input-file` / `--input-stdin` の排他と必須制約
- 不正 JSON
- 権限拒否
- 対象 ID 不存在
- list の filter 組み合わせ
- update の `null` と未指定の差分
- event の日時範囲エラー
- 繰り返しイベントの単一オカレンス更新（`--occurrence-date` 必須）
- 繰り返しイベントの単一オカレンス削除（`--occurrence-date` 必須）
- date-only `dueDate` と datetime `--due-start` / `--due-end` のフィルタ比較

### 手動テスト

- 初回権限要求
- iCloud source 上での `reminder-list list --include-sources`
- reminder の作成、更新、完了、削除
- date-only `dueDate` のリマインダー作成と `--due-start` / `--due-end` フィルタ確認
- calendar event の作成、更新、削除
- 繰り返しイベントの単一オカレンス更新（`--occurrence-date` 指定、他オカレンスが変わらないことを確認）
- 繰り返しイベントの単一オカレンス削除（同上）
- 終日かつ繰り返しイベントに対する `--occurrence-date` の date-only 指定

## MVP 完了条件

以下を満たした時点で MVP を完了とみなす。

- reminder 系 6 コマンドが日常利用に耐える
- `reminder-list list` で list / source discovery ができる
- `calendar list` と `event` 5 コマンドで基本的な予定操作ができる
- 出力契約とエラーコードが docs に固定されている
- Skill から JSON-only で一貫して利用できる

## MVP 後のバックログ状況

実装済み:

1. `reminder uncomplete`
2. `reminder-list get`
3. `reminder-list create`
4. `reminder-list delete`
5. `calendar get`
6. event の alarms 書き込み（相対オフセット）
7. event の `--span this|future` フラグ
8. `event find-free-slots`
9. reminder tags（`notes` 内 `#xxx`、list フィルタ対応）
10. reminder geofence（座標直指定、`location` フィールド）
11. event structured location 書き込み

実装しない:

- reminder recurrence — 利用頻度が低いため未対応（決定済み）
- ~~reminder の時刻アラーム~~ — 当初は未対応としたが、実機で動作を確認して実装した（`docs/decisions/0006-reminder-alarms-and-dedupe-key.md`）
- event recurrence 書き込み — UI 面の設計コストが高いため未対応（決定済み、読み取り DTO のみ対応）
