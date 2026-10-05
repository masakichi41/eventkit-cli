# EventKit CLI 実装計画書

> 注: 詳細な CLI 仕様、アーキテクチャ、実装順は `docs/cli-spec.md`, `docs/architecture.md`, `docs/implementation-plan.md` を正とする。本書と差異がある場合は `docs/` 配下を優先する。

## 概要

macOS の EventKit フレームワークを利用した統合 CLI ツールを Swift で自作し、OpenClaw の Skill として運用する。Apple Calendar と Apple Reminders の両方を一つの CLI で操作可能にし、AI エージェント（OpenClaw）から日常的にカレンダー・リマインダーを自動制御することを目的とする。

## 背景と動機

### 現状の課題

- 現在 AppleScript ベースで操作しているが、細かい制御ができない
- 優先度管理、位置情報ベースのリマインダー、アラームの細かい設定などが手動操作に依存している
- 既存の CLI ツール（remindctl, accli）は基本的な CRUD のみで、要件の大半をカバーできていない

### 既存ツールの調査結果

| ツール | 方式 | カバー範囲 | 不足している機能 |
|--------|------|------------|------------------|
| remindctl (steipete) | Swift / EventKit | リマインダー基本 CRUD | 優先度、ジオフェンス、繰り返し、タグ、アラーム詳細 |
| accli (joargp) | osascript / JXA | カレンダー基本 CRUD | structuredLocation、アラーム設定、繰り返しルール |
| FradSer MCP Server | TypeScript + Swift CLI | リマインダー全般 + カレンダー基本 | MCP プロトコル前提のため OpenClaw Skill 化に不向き |

### MCP ではなく CLI + Skill を選ぶ理由

- **コンテキスト効率**: MCP の tool 定義（JSON Schema）は 1 ツールあたり数百〜数千トークン消費するのに対し、Skill 定義は name + description で約 100 文字
- **運用シンプルさ**: 常駐プロセスが不要。`exec` でコマンドを叩くだけ
- **呼び出しチェーンの浅さ**: `OpenClaw exec → CLI → EventKit` の 3 層で済む
- **デバッグ容易性**: CLI 単体でターミナルからテスト可能

## 実現したいこと

### リマインダー

- リマインダーの一覧取得（日付フィルタ、リスト指定、完了/未完了、優先度フィルタ）
- リマインダーの作成（タイトル、期限、優先度、メモ、タグ、URL）
- リマインダーの編集（各フィールドの個別更新）
- リマインダーの完了マーク・削除
- リマインダーリストの一覧取得・作成・削除
- 繰り返しルールの設定（日次/週次/月次/年次 + カスタム間隔）
- アラームの設定（絶対時刻 / 相対オフセット「30分前」等）
- 複数アラームの追加
- ジオフェンスリマインダーの作成（座標 + 半径 + 到着時 or 出発時に発火）
- タグの付与・フィルタリング

### カレンダー

- カレンダー一覧の取得
- イベントの一覧取得（日付範囲、カレンダー指定、キーワード検索）
- イベントの作成（タイトル、開始/終了日時、場所、メモ、アラーム）
- イベントの編集・削除
- 位置情報付きイベントの作成（structuredLocation による座標・住所付き）
- 終日イベントの作成
- 繰り返しイベントの設定
- 空き時間の検索（指定期間内の空きスロット算出、将来拡張）

### 共通

- 全コマンドで JSON 出力を標準とする
- 人間向け整形出力は当面スコープ外
- エラー時の明確なエラーコードとメッセージ
- TCC 権限の自動確認・リクエスト

### スコープ外（現時点）

- サブタスク（EventKit 公開 API での正式サポートが不十分なため）
- 招待者（attendees）の管理
- CalDAV / Exchange 固有の操作

## 実装フェーズ

### Phase 1: 基盤構築（1〜2日）

- SwiftPM プロジェクトのセットアップ
- コマンドルーター（ArgumentParser）の導入
- `EKEventStore` のシングルトン管理と権限リクエスト処理
- Info.plist のバイナリ埋め込み（`NSCalendarsFullAccessUsageDescription`, `NSRemindersFullAccessUsageDescription`）
- Apple Developer ID によるコード署名設定
- JSON envelope とエラー出力の共通フォーマット定義

**参考になるもの:**
- remindctl の `Package.swift`（EventKit リンク設定、Info.plist 埋め込みの linkerSettings）
  - https://github.com/steipete/remindctl/blob/main/Package.swift
- Apple の swift-argument-parser
  - https://github.com/apple/swift-argument-parser
- remindctl の Commander ベースのコマンドルーティング実装

### Phase 2: リマインダー MVP（2〜3日）

- `reminder list` — リマインダー一覧取得（日付フィルタ、リスト指定、完了/未完了）
- `reminder get` — 単一リマインダー詳細取得
- `reminder create` — 作成（タイトル、期限、優先度、メモ、URL）
- `reminder update` — 編集（各フィールドの個別更新）
- `reminder complete` — 完了マーク
- `reminder delete` — 削除

**参考になるもの:**
- remindctl のリマインダー CRUD 実装全般
  - https://github.com/steipete/remindctl
- Apple 公式サンプルコード EKReminderSuite
  - https://developer.apple.com/library/archive/samplecode/EKReminderSuite/
- EKReminder ドキュメント
  - https://developer.apple.com/documentation/eventkit/ekreminder
- Apple 公式チュートリアル "Loading reminders"
  - https://developer.apple.com/tutorials/app-dev-training/loading-reminders

### Phase 3: Reminder List Discovery（0.5〜1日）

- `reminder-list list` — リマインダーリスト一覧取得
- `--writable-only` による絞り込み
- `--include-sources` による source discovery
- list と source を AI が扱いやすい JSON shape に整える

**参考になるもの:**
- FradSer の mcp-server-apple-events 内の Swift CLI 実装
  - https://github.com/FradSer/mcp-server-apple-events （`bin/` ディレクトリ配下）

### Phase 4: Calendar/Event MVP（2〜3日）

- `calendar list` — カレンダー一覧取得
- `event list` — イベント一覧取得（日付範囲、カレンダー指定、検索）
- `event get` — 単一イベント詳細取得
- `event create` — イベント作成（タイトル、日時、場所、メモ、URL）
- `event update` / `event delete`
- 終日イベント対応
- `event list` の `--start` / `--end` 必須制約

**参考になるもの:**
- accli の osascript ベースのカレンダー操作（ロジック参考、実装方式は異なる）
  - https://github.com/joargp/accli
- EKEvent ドキュメント
  - https://developer.apple.com/documentation/eventkit/ekevent
- EKEvent.structuredLocation
  - https://developer.apple.com/documentation/eventkit/ekevent/structuredlocation
- Creating events and reminders（Apple 公式）
  - https://developer.apple.com/documentation/eventkit/creating-events-and-reminders

### Phase 5: OpenClaw Skill 化（0.5〜1日）

- SKILL.md の作成
  - name / description / metadata（os: darwin, requires bins）
  - 各コマンドの使い方・入出力フォーマット
  - 「いつこの Skill を使うか / 使わないか」の判定基準
- `~/.openclaw/skills/` への配置とテスト
- JSON 出力がエージェントにとって解釈しやすいかの検証・調整

**参考になるもの:**
- OpenClaw 公式の apple-reminders Skill（SKILL.md の構造）
  - https://playbooks.com/skills/openclaw/openclaw/apple-reminders
- accli Skill（カレンダー側の SKILL.md 構造）
  - https://github.com/openclaw/skills/blob/main/skills/joargp/accli/SKILL.md
- OpenClaw Skill フォーマット仕様
  - https://github.com/openclaw/clawhub/blob/main/docs/skill-format.md
- OpenClaw スキルシステムのドキュメント
  - https://docs.openclaw.ai/tools/skills

### Phase 6: MVP 後の基本コマンドと拡張機能（後続）

実装済み:

- `reminder uncomplete`
- `reminder-list get` / `create` / `delete`
- `calendar get`
- event のアラーム書き込み、`--span this|future`、`event find-free-slots`
- reminder tags（`notes` 内 `#xxx`）
- reminder geofence（座標直指定の位置アラーム）
- reminder の時刻アラーム（`dueDate` 基準の相対 / 絶対時刻）と、出典キーによる重複判定 `--dedupe-key`
- event の structured location 書き込み
- `agenda` コマンド（対象日のイベント + due / overdue リマインダーをまとめて取得）
- AI 使いやすさ改善 batch: エラー hint / 相対日付トークン（`today`・`+Nd`・`+Nh` 等）/ 名前指定（`listTitle`・`calendarTitle`・`--list-title`・`--calendar-title`）/ 削除応答の `deletedItem` / 複数 ID `reminder complete`・`uncomplete` / `reminder create` バッチ（`items`）/ 重複ガード `--if-duplicate <warn|skip>`
- Agent Skill の配布: リポジトリの `skills/eventkit-cli/` を唯一のソースとし、Claude Code の plugin marketplace / `npx skills add` / OpenClaw の `openclaw skills install` で配布（`allowed-tools` による eventkit 事前承認付き）。一時期あった `install-skill` コマンドは廃止（`docs/decisions/0005-skill-distribution-via-repository.md`）
- Homebrew 配布（`masakichi41/tap/eventkit-cli`、署名・notarization 済み universal binary）

実装しない（決定済み）:

- reminder の繰り返しルール — 利用頻度が低い
- event の繰り返しルール書き込み — UI 設計コストが高い（読み取りは対応済み）

## 工数見積もり

| フェーズ | 内容 | 想定工数 | 不確実性 |
|----------|------|----------|----------|
| Phase 1 | 基盤構築 | 1〜2日 | 中（TCC 権限・Info.plist 埋め込み・Developer ID 署名で詰まる可能性） |
| Phase 2 | リマインダー MVP | 2〜3日 | 低 |
| Phase 3 | Reminder List Discovery | 0.5〜1日 | 低 |
| Phase 4 | Calendar/Event MVP | 2〜3日 | 低 |
| Phase 5 | OpenClaw Skill 化 | 0.5〜1日 | 中（実機 E2E 確認・JSON 出力調整で追加作業の可能性） |
| **MVP 合計** | | **6〜10日** | |

※ 集中作業時間ベースの見積もり。大学の授業と並行する場合は 2〜3 週間程度のスパンを想定。

## 段階リリース戦略

全フェーズの完了を待たず、段階的に日常使いを開始する。

**MVP リリース（13 コマンド）:**
- Phase 1 〜 Phase 5 を完了
- 対象コマンドは `reminder` 6 個、`reminder-list list`、`calendar list`、`event` 5 個
- リマインダーとイベントの主要な read / mutate が JSON-only で一通り動く状態
- SKILL.md は最小限の内容で配置

**MVP 後の追加（実装済み）:**
- `reminder uncomplete`
- `reminder-list get/create/delete`
- `calendar get`
- event アラーム書き込み、`--span this|future`、`event find-free-slots`
- reminder tags（`notes` 内 `#xxx`）、reminder geofence（座標直指定）
- event structured location 書き込み
- `agenda` コマンド
- AI 使いやすさ改善 batch: エラー hint / 相対日付 / 名前指定（listTitle・calendarTitle）/ deletedItem / 複数 ID complete・uncomplete / reminder バッチ作成 / 重複ガード（`--if-duplicate`）
- SKILL.md を追加コマンドと拡張フィールドに合わせて拡充
- Agent Skill のリポジトリ配布（plugin marketplace / `npx skills add` / OpenClaw。`install-skill` は廃止）
- Homebrew 配布

**実装しない（決定済み）:**
- reminder の繰り返しルール、event の繰り返しルール書き込み

## 将来的な拡張の余地

- **MCP ラッパーの追加**: コアライブラリと CLI エントリーポイントを分離しておけば、将来 MCP の stdio トランスポートを薄く被せるだけで Claude Code / claude.ai 等からも利用可能になる
- **ClawHub への公開**: 当面は見送り（Homebrew 配布とリポジトリからの Skill 配布は実施済み）
- **サブタスク対応**: Apple が EventKit の公開 API でサブタスクを正式サポートした場合に追加
