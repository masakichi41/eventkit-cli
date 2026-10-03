# eventkit-cli

macOS の EventKit を使って Apple Reminders と Apple Calendar を JSON-only で操作する CLI。
AI エージェント（OpenClaw 等）から `exec` で呼び出されることを主用途として設計されている。

- 出力は常に JSON envelope（`{"ok": true, ...}` / `{"ok": false, "error": ...}`）。エラーには復旧手順の `hint` が付く
- 変更系は ID 指定前提（曖昧一致での mutation はしない）。リスト / カレンダーは名前（`listTitle` / `calendarTitle`）でも指定可
- `create` / `update` の入力は `--input-json` / `--input-file` / `--input-stdin` の 3 系統
- 日時は ISO 8601 のほか相対トークン（`today` / `+3d` 等）も受け付ける

## 動作要件

- macOS 13 以降
- Swift 5.9 以降（Xcode 15 同梱の toolchain で OK）
- Apple Calendar / Apple Reminders への TCC アクセス権限

## インストール

### 1. バイナリの導入

Homebrew（推奨。署名・notarization 済みの universal binary が入る）:

```bash
brew install masakichi41/tap/eventkit-cli
eventkit --version
```

またはソースからビルド:

```bash
git clone https://github.com/masakichi41/eventkit-cli.git
cd eventkit-cli
swift build -c release
cp .build/release/eventkit /usr/local/bin/eventkit
```

`/usr/local/bin` 以外でも、`PATH` が通っているディレクトリならどこでもよい。ソースビルドで `install-skill` を使う場合は、リソースバンドル `.build/release/eventkit-cli_EventKitCLI.bundle` もバイナリと同じディレクトリに置くこと（Homebrew 経由なら自動で配置される）。

### 2. TCC (Calendars / Reminders) 権限を付与

eventkit は EventKit フレームワーク経由で Calendar / Reminders に触るため macOS の TCC 許可が要る。
用途説明キー (`NSCalendarsFullAccessUsageDescription` / `NSRemindersFullAccessUsageDescription`) は実行バイナリの Info.plist に埋め込み済み。

初回は Calendar と Reminders を 1 回ずつ叩いて、表示されるダイアログで「OK」を押す:

```bash
eventkit calendar list      # → Calendar 許可ダイアログ
eventkit reminder-list list # → Reminders 許可ダイアログ
```

拒否してしまった / ダイアログが出なかったときは、System Settings → Privacy & Security → Calendars / Reminders で `eventkit`（または親プロセスの Terminal / OpenClaw）のトグルを ON にする。許可されていない状態で実行すると `PERMISSION_DENIED` (exit 3) が返る。

### 3. エージェントに Skill を登録

OpenClaw 向け:

```bash
eventkit install-skill openclaw
```

これで `~/.openclaw/workspace/skills/eventkit-cli/SKILL.md` に Skill が配置される。
OpenClaw を再起動すれば Skill 一覧に現れ、Apple Reminders / Apple Calendar 関連の依頼を受けたときに自動で利用される。

Claude Code 向け（グローバル / パーソナルスコープ）:

```bash
eventkit install-skill claude-code
```

これで `~/.claude/skills/eventkit-cli/SKILL.md` に Agent Skill が配置され、全プロジェクトの Claude Code セッションで利用可能になる。再起動不要（実行中のセッションにも即時反映される）。frontmatter の `allowed-tools: "Bash(eventkit *)"` により、スキル起動中の `eventkit` コマンドは権限プロンプト無しで実行される。

オプション（両 runtime 共通）:

| フラグ | 用途 |
|---|---|
| `--dest <path>` | 設置先を変更（デフォルトは openclaw: `~/.openclaw/workspace/skills/eventkit-cli`、claude-code: `~/.claude/skills/eventkit-cli`） |
| `--dry-run` | 書き込まず、設置内容を JSON で確認 |
| `--force` | 既存ファイルを上書き |

```bash
# 何が入るか先に確認
eventkit install-skill claude-code --dry-run

# プロジェクトスコープ（リポジトリ同梱）で入れる場合
eventkit install-skill claude-code --dest /path/to/repo/.claude/skills/eventkit-cli

# 既存スキルを上書き
eventkit install-skill claude-code --force
```

Skill 本体（`SKILL.md`）は `Sources/EventKitCLI/Skills/<runtime>/SKILL.md` に同梱されており、
ビルド成果物に埋め込まれる。内容を編集したい場合はそのファイルを書き換え、
`swift build -c release` でビルドし直して `eventkit install-skill <runtime> --force` で再配置する。
`openclaw` と `claude-code` の SKILL.md は frontmatter のみ異なり本文は共通なので、本文を編集するときは両方に同じ変更を入れる。

## OpenClaw からの使い方

Skill 登録 (Step 3) 後は、OpenClaw に普段どおり日本語または英語で話しかけるだけでよい。
Skill の `description` が依頼内容を検出し、本文に書かれたフローに従って `eventkit` を呼び出す。

例（左がユーザー発話、右が Skill が起動するコマンド）:

| ユーザー発話 | Skill が起動する流れ |
|---|---|
| 「明日 14 時から 15 時に田中さんと打ち合わせ入れて」 | `calendar list` → 個人カレンダー判定 → `event create` |
| 「牛乳と卵を買い物リストに追加」 | `reminder create` に `listTitle: "買い物"` でまとめて作成（`items`） |
| 「今日の予定教えて」 | `agenda`（イベント + 期限到来 / 期限切れリマインダーを一括取得） |
| 「今週の予定教えて」 | 月〜日の範囲を計算 → `event list --start ... --end ...` |
| 「14-17 時で 30 分空いてるところ教えて」 | `event find-free-slots --min-duration 30` |
| 「会議の 15 分前にアラーム付けて」 | `event create` に `alarms: [{"offsetMinutes": -15}]` |
| 「家に帰ったらゴミ出しのリマインダー」 | `reminder create` に geofence (`location` フィールド) |

リスト名やカレンダー名が明示されなかった場合、Skill のルールに従って依頼内容に合うリスト・カレンダーを選ぶ（先頭要素を機械的に選ぶことはしない。判断がつかない場合は OpenClaw が候補をユーザーに提示して確認）。
詳細な発話パターンと選択ルールは [`Sources/EventKitCLI/Skills/openclaw/SKILL.md`](Sources/EventKitCLI/Skills/openclaw/SKILL.md) を参照。

## クイックスタート（直接実行）

```bash
# リスト一覧（書き込み可能なものだけ）
eventkit reminder-list list --writable-only

# リマインダー作成（リスト名指定・相対期限。ID discovery 不要）
eventkit reminder create --input-json '{
  "title": "牛乳を買う",
  "listTitle": "買い物",
  "dueDate": "tomorrow",
  "priority": "medium"
}'

# リマインダーをまとめて作成（バッチ）
eventkit reminder create --input-json '{
  "items": [
    {"title": "卵", "listTitle": "買い物"},
    {"title": "牛乳", "listTitle": "買い物"}
  ]
}'

# 今日の予定（イベント + 期限到来 / 期限切れリマインダー）を一括取得
eventkit agenda

# 期間指定でイベント一覧を取得（相対トークンも可）
eventkit event list \
  --start today \
  --end   +1d \
  --limit 10

# 15 分前アラーム付きでイベント作成
eventkit event create --input-json '{
  "title": "会議",
  "calendarId": "CAL_ID",
  "start": "2026-04-10T14:00:00+09:00",
  "end":   "2026-04-10T15:00:00+09:00",
  "alarms": [{"offsetMinutes": -15}]
}'
```

詳細な引数・JSON フォーマットは [`docs/cli-spec.md`](docs/cli-spec.md) を参照。

## コマンド一覧

| グループ | コマンド | 説明 |
|---|---|---|
| `reminder` | `list` / `get` / `create` / `update` / `complete` / `uncomplete` / `delete` | リマインダー CRUD（`create` はバッチ・重複ガード対応、`complete` / `uncomplete` は複数 ID 対応） |
| `reminder-list` | `list` / `get` / `create` / `delete` | リマインダーリスト管理 |
| `calendar` | `list` / `get` | カレンダー参照 |
| `event` | `list` / `get` / `create` / `update` / `delete` / `find-free-slots` | イベント CRUD と空き時間検索（`create` は重複ガード対応） |
| `agenda` | (トップレベル) | 対象日のイベント + due / overdue リマインダーをまとめて取得 |
| `install-skill` | `openclaw` / `claude-code` | バンドル済み Skill の設置（OpenClaw / Claude Code） |

### サポートする拡張機能

- イベントの **アラーム書き込み**（相対オフセット、例: `[{"offsetMinutes": -15}]`）
- イベントの **structuredLocation 書き込み**（緯度経度付きで地図表示）
- イベントの **`--span this|future` フラグ**（繰り返しイベントの単一/以降のオカレンス変更）
- リマインダーの **タグ**（`notes` 内の `#xxx` 形式の疑似タグ、`reminder list --tag` フィルタ対応）
- リマインダーの **位置ベース通知 (geofence)**（座標 + 半径 + enter/leave）
- イベント・リマインダーの繰り返しルール、アラーム、structuredLocation の **読み取り**

### AI エージェント向けの使いやすさ

- **`agenda` コマンド**: 対象日のイベント + 期限到来 / 期限切れリマインダーを 1 回の呼び出しで取得
- **相対日付トークン**: `today` / `tomorrow` / `yesterday` / `+Nd` / `-Nd` / `+Nh` / `-Nh` を日時引数や `dueDate` / `start` / `end` に使用可。`list` 応答には解決後の `resolvedRange` が付く
- **名前による対象指定**: `create` / `update` の `listTitle` / `calendarTitle`、`list` フィルタの `--list-title` / `--calendar-title`（ID discovery 往復を省略）
- **バッチ作成**: `reminder create` の `items`（1〜50 件、検証先行・1 件でも不正なら何も作成しない）
- **複数 ID 完了**: `reminder complete` / `uncomplete` の複数 `--id`
- **重複ガード**: `reminder create` / `event create` の `--if-duplicate <warn|skip>`
- **自己回復しやすいエラー**: エラー応答に復旧手順の `hint`、名前解決失敗時の候補 ID などを付与

### 非対応（仕様上の決定事項）

- リマインダーの繰り返しルールの作成・変更
- リマインダーの時刻ベースアラーム（EventKit 側の挙動が不安定なため）
- イベントの繰り返しルールの書き込み（読み取りのみ対応）
- サブタスク、attendees の管理（EventKit 公開 API でのサポートが不十分）

## プロジェクト構成

```
Sources/
  EventKitCore/    EventKit ラッパー、DTO、Service 層
  EventKitCLI/     swift-argument-parser ベースのコマンド定義
    Skills/
      openclaw/     OpenClaw Skill ソース（ビルド時にバイナリへ埋め込まれる）
      claude-code/  Claude Code Skill ソース（同上。本文は openclaw と共通）
  eventkit/        実行エントリーポイント + Info.plist
Tests/
  EventKitCoreTests/
  EventKitCLITests/
docs/
  cli-spec.md                          CLI 仕様の正
  architecture.md                      アーキテクチャ概要
  architecture-detail.md               アーキテクチャ詳細
  implementation-plan.md               MVP 実装計画
  implementation-plan-skill-install.md install-skill 実装計画
  decisions/                           ADR
SKILL.md           人間向け Skill リファレンス（OpenClaw 用は埋め込み版が正）
PLAN.md            プロジェクト計画書
```

## 開発

```bash
swift build         # デバッグビルド
swift test          # テスト実行
swift run eventkit  # 実行（デバッグビルド）
```

## ドキュメント

- [`Sources/EventKitCLI/Skills/openclaw/SKILL.md`](Sources/EventKitCLI/Skills/openclaw/SKILL.md) — OpenClaw 向け Skill 本体（`install-skill openclaw` で配置されるソース）
- [`Sources/EventKitCLI/Skills/claude-code/SKILL.md`](Sources/EventKitCLI/Skills/claude-code/SKILL.md) — Claude Code 向け Agent Skill 本体（`install-skill claude-code` で配置されるソース）
- [`SKILL.md`](SKILL.md) — 人間向け Skill リファレンス（旧版）
- [`docs/cli-spec.md`](docs/cli-spec.md) — CLI 仕様の正。各コマンドの引数と入出力 JSON
- [`docs/architecture.md`](docs/architecture.md) / [`docs/architecture-detail.md`](docs/architecture-detail.md) — アーキテクチャ
- [`docs/implementation-plan.md`](docs/implementation-plan.md) — MVP 実装計画
- [`docs/implementation-plan-skill-install.md`](docs/implementation-plan-skill-install.md) — install-skill 実装計画
- [`docs/decisions/`](docs/decisions/) — 設計判断記録（ADR）
- [`PLAN.md`](PLAN.md) — プロジェクトの背景と全体計画
