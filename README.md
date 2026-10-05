# eventkit-cli

macOS の EventKit を使って Apple Reminders と Apple Calendar を JSON-only で操作する CLI。
AI エージェント（Claude Code、OpenClaw 等）から呼び出されることを主用途として設計されている。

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

`/usr/local/bin` 以外でも、`PATH` が通っているディレクトリならどこでもよい。必要なのはバイナリ 1 つだけ。

### 2. TCC (Calendars / Reminders) 権限を付与

eventkit は EventKit 経由で Calendar / Reminders に触るため、macOS の TCC の許可が要る。
用途説明キー (`NSCalendarsFullAccessUsageDescription` / `NSRemindersFullAccessUsageDescription`) は実行バイナリの Info.plist に埋め込み済み。

**権限は eventkit ではなく、eventkit を起動したアプリ（Terminal / iTerm2 / Ghostty など）に付与される。** システム設定の一覧に出るのもそのアプリで、eventkit の項目は現れない。

初回は、普段使うターミナルアプリから Calendar と Reminders を 1 回ずつ叩き、表示されるダイアログで許可する:

```bash
eventkit calendar list      # → Calendar 許可ダイアログ
eventkit reminder-list list # → Reminders 許可ダイアログ
```

- 許可はターミナルアプリごとに必要。Terminal で許可しても iTerm2 から使うなら iTerm2 でもう一度ダイアログを出す
- System Settings → Privacy & Security → Calendars / Reminders のパネルには「+」ボタンが無く、アプリを手で追加できない。一覧に無いアプリは、そのアプリから一度 eventkit を実行してダイアログを出す。拒否してしまった場合は、このパネルでそのアプリのトグルを ON にする
- 許可されていない状態で実行すると `PERMISSION_DENIED`（exit 3）が返る。`error.details.status`（`denied` / `restricted` / `writeOnly` / `notGranted` / `sandboxBlocked`）と `error.hint` で原因と対処が分かる
- ターミナル経由で使う限り、`brew upgrade` や再ビルドでバイナリが入れ替わっても権限は外れない（権限の持ち主がターミナルアプリのため）
- 次の起動経路では、ダイアログが出ずに失敗することがある（未検証）: VS Code などの Electron 製アプリの統合ターミナル、Claude デスクトップアプリ、SSH セッション、launchd から起動されるプロセス（OpenClaw の gateway など）。その場合は普段のターミナルアプリから使うか、起動元アプリの権限を確認する
- Claude Code のサンドボックスを有効にしている場合は、EventKit のサービスへの接続が止められて `PERMISSION_DENIED`（`details.status: "sandboxBlocked"`）になる。Claude Code の settings に次のどちらかを追加する:

  ```json
  { "sandbox": { "network": { "allowMachLookup": ["com.apple.CalendarAgent", "com.apple.remindd"] } } }
  ```

  ```json
  { "sandbox": { "excludedCommands": ["eventkit *"] } }
  ```

権限をリセットしてダイアログを出し直したいときは、アプリの bundle ID を指定して `tccutil` を実行する:

```bash
tccutil reset Calendar com.apple.Terminal
tccutil reset Reminders com.apple.Terminal
# iTerm2: com.googlecode.iterm2 / Ghostty: com.mitchellh.ghostty
```

### 3. エージェントに Skill を登録

Skill の本体は [`skills/eventkit-cli/SKILL.md`](skills/eventkit-cli/SKILL.md)（と `references/`）の 1 本で、次の 3 つの経路はどれもこのファイルを配布する。**1 つのエージェントにつき 1 つの経路だけを使う**（重ねると同じ Skill が二重に読み込まれる）。

#### Claude Code: plugin marketplace

```bash
claude plugin marketplace add masakichi41/eventkit-cli
claude plugin install eventkit-cli@eventkit-cli
```

Claude Code のセッション中なら `/plugin marketplace add masakichi41/eventkit-cli` → `/plugin install eventkit-cli@eventkit-cli` でもよい。Skill の frontmatter の `allowed-tools: "Bash(eventkit *)"` により、Skill の実行中は `eventkit` コマンドが権限プロンプト無しで動く。

更新: このリポジトリは plugin の `version` を固定していないので、`main` の commit が新しくなるたびに新しいバージョンとして扱われる。ただし公式以外の marketplace は既定で自動更新がオフなので、次のどちらかで取り込む。

- `/plugin` の Marketplaces タブで eventkit-cli の自動更新を有効にする
- 手動で `claude plugin marketplace update eventkit-cli` → `claude plugin update eventkit-cli@eventkit-cli` を実行する

#### 多数のエージェント共通: `npx skills add`

[vercel-labs/skills](https://github.com/vercel-labs/skills) の CLI で、Claude Code や OpenClaw を含む多数のエージェントに入れられる。

```bash
npx skills add masakichi41/eventkit-cli            # 対話的にエージェントと範囲を選ぶ
npx skills add masakichi41/eventkit-cli -g -a openclaw   # 例: OpenClaw にユーザー全体で入れる
```

`-g` を付けないとカレントディレクトリのプロジェクト（`.claude/skills/`、OpenClaw のワークスペースの `skills/` など）に入る。更新は `npx skills update`。

#### OpenClaw: `openclaw skills install`

`openclaw skills install git:<owner>/<repo>` は **リポジトリ直下の `SKILL.md`** を読む仕様で、Skill を `skills/eventkit-cli/` に置いているこのリポジトリには使えない。OpenClaw の CLI で入れる場合は、クローンしたうえで Skill のディレクトリを指定する:

```bash
git clone https://github.com/masakichi41/eventkit-cli.git
openclaw skills install ./eventkit-cli/skills/eventkit-cli --global   # ~/.openclaw/skills（全エージェント共有）に入る
```

`--global` を外すとアクティブなワークスペースの `skills/` に入る。frontmatter の `metadata.openclaw` で `os: ["darwin"]` と `requires.bins: ["eventkit"]` を宣言しているので、macOS で `eventkit` が PATH にあるときだけ有効になる。Homebrew の install spec も宣言しているので、eventkit が未導入なら OpenClaw の macOS Skills UI から入れられる。

#### 以前 `eventkit install-skill` を使っていた場合

`eventkit install-skill` は廃止した（[ADR 0005](docs/decisions/0005-skill-distribution-via-repository.md)）。以前に入れたファイルは自動では消えない。

- Claude Code: `~/.claude/skills/eventkit-cli/` が残っていると、plugin 版の Skill と二重に読み込まれる。plugin 版に移るときはこのディレクトリを削除する
- OpenClaw: `~/.openclaw/workspace/skills/eventkit-cli/` が残っていると、ワークスペースの Skill が最優先で使われ、新しく入れた版が隠れる。古い版（frontmatter の `os` が `"macos"` のもの）は OpenClaw のプロンプトに載らないので、削除してから入れ直す

## エージェントからの使い方

Skill 登録 (Step 3) 後は、エージェントに普段どおり日本語または英語で話しかけるだけでよい。
Skill の `description` が依頼内容を検出し、本文に書かれたフローに従って `eventkit` を呼び出す。

例（左がユーザー発話、右が Skill が起動するコマンド）:

| ユーザー発話 | Skill が起動する流れ |
|---|---|
| 「明日 14 時から 15 時に田中さんと打ち合わせ入れて」 | 依頼内容から `calendarTitle` を推定して `event create`（外れたらエラーの候補一覧から選び直す） |
| 「牛乳と卵を買い物リストに追加」 | `reminder create` に `listTitle: "買い物"` の `items` でまとめて作成 |
| 「今日の予定教えて」 | `agenda`（イベント + 期限到来 / 期限切れリマインダーを一括取得） |
| 「今週の予定教えて」 | `event list --start <月曜 00:00> --end <翌週月曜 00:00>`（ISO 8601 で日境界を指定） |
| 「14-17 時で 30 分空いてるところ教えて」 | `event find-free-slots --start <14:00> --end <17:00> --min-duration 30` |
| 「会議の 15 分前にアラーム付けて」 | `event create` に `alarms: [{"offsetMinutes": -15}]` |
| 「家に帰ったらゴミ出しのリマインダー」 | `reminder create` に geofence (`location` フィールド) |

リスト名やカレンダー名が明示されなかった場合、Skill のルールに従って依頼内容に合うリスト・カレンダーを選ぶ（先頭要素を機械的に選ぶことはしない。判断がつかない場合はエージェントが候補をユーザーに提示して確認する）。
詳細な発話パターンと選択ルールは [`skills/eventkit-cli/SKILL.md`](skills/eventkit-cli/SKILL.md) を参照。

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
  --end   tomorrow \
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

### サポートする拡張機能

- イベントとリマインダーの **アラーム書き込み**（相対オフセット `[{"offsetMinutes": -15}]` / 絶対時刻 `[{"absoluteDate": "..."}]`。リマインダーの相対は時刻付きの `dueDate` 基準）
- イベントの **structuredLocation 書き込み**（緯度経度付きで地図表示）
- イベントの **`--span this|future` フラグ**（繰り返しイベントの単一/以降のオカレンス変更）
- リマインダーの **タグ**（`notes` 内の `#xxx` 形式の疑似タグ、`reminder list --tag` フィルタ対応）
- リマインダーの **位置ベース通知 (geofence)**（座標 + 半径 + enter/leave）
- イベント・リマインダーの繰り返しルール、アラーム、structuredLocation の **読み取り**

### AI エージェント向けの使いやすさ

- **`agenda` コマンド**: 対象日のイベント + 期限到来 / 期限切れリマインダーを 1 回の呼び出しで取得
- **相対日付トークン**: `today` / `tomorrow` / `yesterday` / `+Nd` / `-Nd` / `+Nh` / `-Nh` を日時引数や `dueDate` / `start` / `end` に使用可。日境界（00:00）になるのは `today` / `tomorrow` / `yesterday` と date-only の文脈だけで、時刻の文脈の `+Nd` は「現在時刻 + N×24 時間」。`list` 応答には解決後の `resolvedRange` が付く
- **名前による対象指定**: `create` / `update` の `listTitle` / `calendarTitle`、`list` フィルタの `--list-title` / `--calendar-title`（ID discovery 往復を省略）
- **バッチ作成**: `reminder create` の `items`（1〜50 件、検証先行・1 件でも不正なら何も作成しない）
- **複数 ID 完了**: `reminder complete` / `uncomplete` の複数 `--id`
- **重複ガード**: `reminder create` / `event create` の `--if-duplicate <warn|skip>`。`--dedupe-key src:<出典ID>` で出典キーによる判定に切り替えられる（タイトルや期限が変わっても同じ出典を二重に作らない）
- **自己回復しやすいエラー**: エラー応答に復旧手順の `hint`、名前解決失敗時の候補 ID などを付与

### 非対応（仕様上の決定事項）

- リマインダーの繰り返しルールの作成・変更
- イベントの繰り返しルールの書き込み（読み取りのみ対応）
- サブタスク、attendees の管理（EventKit 公開 API でのサポートが不十分）

## プロジェクト構成

```
Sources/
  EventKitCore/    EventKit ラッパー、DTO、Service 層
  EventKitCLI/     swift-argument-parser ベースのコマンド定義
  eventkit/        実行エントリーポイント + Info.plist
skills/
  eventkit-cli/    Agent Skill（SKILL.md + references/）。全配布経路で共通の唯一のソース
.claude-plugin/    Claude Code の marketplace.json / plugin.json
Tests/
  EventKitCoreTests/
  EventKitCLITests/
docs/
  cli-spec.md                          CLI 仕様の正
  architecture.md                      アーキテクチャ概要
  architecture-detail.md               アーキテクチャ詳細
  implementation-plan.md               MVP 実装計画
  implementation-plan-skill-install.md install-skill 実装計画（廃止済み・履歴）
  RELEASING.md                         リリース手順
  decisions/                           ADR
PLAN.md            プロジェクト計画書
```

## 開発

```bash
swift build         # デバッグビルド
swift test          # テスト実行
swift run eventkit  # 実行（デバッグビルド）
```

Skill（`skills/eventkit-cli/`）はビルドと無関係で、編集して `main` に push すれば配布元に反映される。marketplace / plugin / Skill の形式は `claude plugin validate .` で確認できる（plugin の `version` 未指定の警告は意図どおり）。

## ドキュメント

- [`skills/eventkit-cli/SKILL.md`](skills/eventkit-cli/SKILL.md) — Agent Skill 本体（Claude Code / OpenClaw / `npx skills` 共通）
- [`docs/cli-spec.md`](docs/cli-spec.md) — CLI 仕様の正。各コマンドの引数と入出力 JSON
- [`docs/architecture.md`](docs/architecture.md) / [`docs/architecture-detail.md`](docs/architecture-detail.md) — アーキテクチャ
- [`docs/implementation-plan.md`](docs/implementation-plan.md) — MVP 実装計画
- [`docs/implementation-plan-skill-install.md`](docs/implementation-plan-skill-install.md) — install-skill 実装計画（廃止済み。経緯の記録）
- [`docs/RELEASING.md`](docs/RELEASING.md) — リリース手順（Homebrew 配布）
- [`docs/decisions/`](docs/decisions/) — 設計判断記録（ADR）
- [`PLAN.md`](PLAN.md) — プロジェクトの背景と全体計画
