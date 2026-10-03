# SKILL.md 設計ノート

このドキュメントは、EventKit CLI を OpenClaw Skill として公開する際の設計指針をまとめる。

> **注: 初期（MVP 前）の設計ノート**。実際の Skill は [`skills/eventkit-cli/SKILL.md`](../skills/eventkit-cli/SKILL.md)（と `references/`）で、Claude Code / OpenClaw 共通の 1 本として運用している（[ADR 0005](decisions/0005-skill-distribution-via-repository.md)）。その後の機能追加（`listTitle` / `calendarTitle` による名前指定、`agenda`、相対日付トークン、エラーの `hint` など）で、以下のうち「デフォルト挙動の明記」と「エラー時の対処パターン」は古くなっている。現行の内容は Skill 本体と `docs/cli-spec.md` を正とする。

## 推奨ワークフロー

AI には以下のパターンを推奨する:

**リマインダー:**

1. `reminder list` で候補と ID を取得する
2. 対象の `id` を確定する
3. `reminder get` で詳細を確認する（必要に応じて）
4. `reminder update` / `complete` / `delete` を `--id` で実行する

**イベント:**

1. `event list` で候補と ID + `occurrenceDate` を取得する
2. 対象の `id` を確定する。繰り返しイベントの場合は `occurrenceDate` も確定する
3. `event get` で詳細を確認する（繰り返しイベントでは `--occurrence-date` が必須）
4. `event update` / `delete` を実行する（繰り返しイベントでは `--occurrence-date` が必須。単一オカレンスのみ変更）

変更系は必ず ID 指定前提。タイトルや曖昧な条件での変更は受け付けない。
繰り返しイベントの変更は `id` + `occurrenceDate` の組で対象を特定する。

## デフォルト挙動の明記

SKILL.md には以下のデフォルト挙動を明記する:

- `reminder list` はデフォルトで未完了 (`open`) のみ返す
- `reminder create` の `listId` は必須。事前に `reminder-list list` で取得する（※現在は `listTitle` による名前指定もでき、discovery は不要）
- `event create` の `calendarId` は必須。事前に `calendar list` で取得する（※現在は `calendarTitle` による名前指定もでき、discovery は不要）
- `--limit` のデフォルトは 10（`reminder list` と `event list` のみ。`reminder-list list` / `calendar list` は全件返却）

## エラー時の対処パターン

| エラーコード | AI がとるべきアクション |
|-------------|----------------------|
| `PERMISSION_DENIED` | ユーザーに「システム設定 > プライバシーとセキュリティ」で権限を許可するよう案内する |
| `NOT_FOUND` | ID が無効になった可能性がある。`list` で ID を再取得してリトライする |
| `INVALID_ARGUMENT` | 引数を見直す。日時のオフセット漏れ、必須フィールドの欠落を確認 |
| `JSON_INPUT_INVALID` | JSON の構文エラーまたはスキーマ不一致。入力を修正して再送 |
| `SAVE_FAILED` | EventKit の保存に失敗。リトライしても解決しない場合はユーザーに報告 |
| `SOURCE_NOT_WRITABLE` | 読み取り専用のソースに書き込もうとした。`--writable-only` で書き込み可能な list/calendar を確認 |

※ 現行のエラーコード一覧（`DATE_RANGE_INVALID` / `UNSUPPORTED_FEATURE` / `IO_FAILED` / `ALREADY_EXISTS` / `INTERNAL_ERROR` を含む）と、`PERMISSION_DENIED` の `details.status` に応じた対処は [`skills/eventkit-cli/references/errors.md`](../skills/eventkit-cli/references/errors.md) を参照。

## calendarItemIdentifier の安定性に関する注意

EventKit の `calendarItemIdentifier` は以下の状況で変わることがある:

- iCloud 同期後
- アイテムが別のカレンダー/リストに移動されたとき
- macOS のアップデート後

**SKILL.md への記載事項:**
- ID は短期間のみ有効とみなすこと
- 変更操作の直前に `list` / `get` で ID を再取得することを推奨
- `NOT_FOUND` エラーが返った場合、ID の再取得をまず試みること

## トークン節約パターン

- `--limit` を適切に設定し、不要な大量データの取得を避ける
- 詳細が必要な場合のみ `get` を使い、一覧では summary で判断する
- `event list` の期間指定は必要最小限にする（1 年分取得などはしない）

## やってはいけないこと

- `delete` をユーザーの確認なしに実行しない
- `event list` で長期間（1 ヶ月超など）を一度に取得しない
- 存在確認せずに `update` / `delete` を実行しない（先に `get` で確認）
- 複数の変更を行う際に、古い ID をキャッシュして使い回さない
