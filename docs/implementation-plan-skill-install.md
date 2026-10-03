# Skill Install 実装計画

> **注: この計画で実装した `eventkit install-skill` は廃止した**（2026-10-03、[ADR 0005](decisions/0005-skill-distribution-via-repository.md)）。コマンド、リソースバンドル、`Sources/EventKitCLI/Skills/` は削除済みで、Skill は `skills/eventkit-cli/SKILL.md` の 1 本をリポジトリから配布している（Claude Code の plugin marketplace / `npx skills add` / OpenClaw）。また、下記の frontmatter スキーマの `os: ["macos"]` は誤りで、OpenClaw が受け付ける値は `darwin` / `linux` / `win32`。トップレベルの `version` / `emoji` も OpenClaw には読まれない。以下は当時の計画の記録として残す。

## 前提

- 対象: OpenClaw から `eventkit` CLI を利用するための Skill 同梱と、ワンコマンド設置機能
- 範囲外: ClawHub への publish、Claude Code skill / Cursor rule 等の他 runtime 対応（将来 `Skills/<runtime>/` を増やす想定で構造だけ用意）
- 設置先デフォルト: `~/.openclaw/workspace/skills/eventkit-cli/`（OpenClaw のグローバル skill ディレクトリ）
- 既存の repo 直下 `SKILL.md` は人間向け readable doc としてそのまま残す（OpenClaw 用とは別ソース）

## OpenClaw Skill 仕様の要点

- Skill 1 件 = 1 ディレクトリ。スラッグは `^[a-z0-9][a-z0-9-]*$`
- `SKILL.md` 必須。YAML frontmatter + Markdown 本文
- frontmatter で利用するもの: `name` / `description` / `version` / `emoji` / `homepage` / `metadata.openclaw.os` / `metadata.openclaw.requires.bins`
- 起動時に `eligible` な skill が system prompt に XML で自動注入される（明示インストール後すぐ利用可）

## 実装ステップ

### Step 1. Skills/openclaw/ ソースの作成

目的:
OpenClaw 仕様に合致した SKILL.md を repo 内に置く。

作業:

- `Skills/openclaw/SKILL.md` を新規作成
- frontmatter は下記スキーマで固定
- 本文は既存 `/SKILL.md` の内容（122 行）をベースにし、OpenClaw のベストプラクティス「instruct what to do, not how to be an AI」に沿って簡潔化
- 必要なら `Skills/openclaw/cli-spec-summary.md` を追加（`docs/cli-spec.md` のうち AI 利用時に頻出する引数表だけを抜粋。任意）

frontmatter スキーマ:

```yaml
---
name: eventkit-cli
description: Operate Apple Reminders and Apple Calendar via the eventkit JSON-only CLI on macOS.
version: 0.1.0
emoji: 📅
homepage: https://github.com/masakichi41/eventkit-cli
metadata:
  openclaw:
    os: ["macos"]
    requires:
      bins: ["eventkit"]
---
```

完了条件:

- `Skills/openclaw/SKILL.md` が OpenClaw 仕様の frontmatter を持つ
- 本文に「いつ使うか / いつ使わないか / 推奨フロー / 代表例 / エラー処理」が揃う
- 既存 `/SKILL.md` は手を入れない（並行運用）

### Step 2. Swift Package resources 化

目的:
`eventkit` バイナリ単体で skill 内容を配布できるようにする。

作業:

- `Package.swift` の `EventKitCLI` ターゲットに `resources: [.copy("../../Skills/openclaw")]` を追加
  - 相対パス指定が通らない場合は `Skills/openclaw` を `Sources/EventKitCLI/Resources/skills/openclaw/` にミラーする方針へ切り替え（最小ボイラープレートで済むほうを採用）
- `Bundle.module` から skill bundle を列挙する内部 helper を追加（例: `EventKitCLI/Resources/SkillBundle.swift`）
- バンドル内ファイル列挙は固定の許可拡張子（`.md`）に絞る

完了条件:

- `swift build` 後、ビルド成果物 `.build/release/eventkit` のみで skill 設置が可能（repo 不要）
- `Bundle.module` から `SKILL.md` のテキストを取り出せる単体テストが通る

### Step 3. install-skill コマンド実装

目的:
`eventkit install-skill openclaw` を提供する。

作業:

- `Sources/EventKitCLI/Commands/InstallSkill/` 配下に以下を新設:
  - `InstallSkillGroup.swift`（subcommand: `openclaw`）
  - `InstallSkillOpenClaw.swift`（実体）
- `Root.swift` の subcommands に `InstallSkillGroup.self` を追加
- フラグ:
  - `--dest <path>`（default: `$HOME/.openclaw/workspace/skills/eventkit-cli`）
  - `--force`（既存ディレクトリの上書きを許可）
  - `--dry-run`（書き込まずに対象パスとファイル一覧のみ JSON で返す）
- 出力: 既存コマンド同様の `OutputWriter.writeSuccess(...)` で envelope を返す
  - 成功時 payload: `{installedTo: <abs path>, files: [<basename>...], version: <skill version>, runtime: "openclaw"}`
- エラーコード:
  - `INVALID_ARGUMENT`: dest が空文字 / 解決できない
  - `ALREADY_EXISTS`: dest が空でなく `--force` も `--dry-run` も無い
  - `IO_FAILED`: 書き込み失敗
- チルダ展開ポリシー: 引数の先頭 `~/` のみ `$HOME` に置換（`~user` 形式は非対応、エラー）

完了条件:

- `eventkit install-skill openclaw --dry-run` が JSON envelope を返す
- 何も無いディレクトリへの実書き込みが成功し SKILL.md が配置される
- 既存ディレクトリに対し `--force` 無しで `ALREADY_EXISTS` を返す
- `--force` で再実行が冪等に成功する

### Step 4. テスト

目的:
既存 `EventKitCLITests` パターンに沿った最小カバレッジ。

自動テスト:

- `--dry-run` 時の出力 envelope shape
- 一時ディレクトリへのインストール後、`SKILL.md` の存在と冒頭バイト（YAML frontmatter `---`）の検証
- `--force` 無しで `ALREADY_EXISTS` を返す
- 不正な dest（空文字）で `INVALID_ARGUMENT`

手動テスト:

- `~/.openclaw/workspace/skills/eventkit-cli/` にインストールできる
- OpenClaw を再起動 / `/new` で skill が一覧に現れる（OpenClaw 環境がある場合）

### Step 5. ドキュメント反映

目的:
README と既存 docs に install-skill 経路を反映する。

作業:

- `README.md` の「OpenClaw Skill として使う場合は ~/.openclaw/workspace/skills/...」記述を `eventkit install-skill openclaw` の案内に差し替え（手動コピーの手順は残しても良い）
- `docs/cli-spec.md` に `install-skill openclaw` の項を追加
- ADR `docs/decisions/0004-skill-install.md` を追加（別ファイル参照）

完了条件:

- README からワンコマンドで OpenClaw に導入できる手順が読み取れる
- ADR で配置・配布方式の判断が固定されている

## テスト観点（横断）

- skill bundle の resource ロード失敗を `IO_FAILED` でラップする
- dest がシンボリックリンクの場合の挙動（解決後の絶対パスを `installedTo` に返す）
- `--dry-run` と `--force` の同時指定は `INVALID_ARGUMENT`

## 完了条件

- `eventkit install-skill openclaw` が単独実行で `~/.openclaw/workspace/skills/eventkit-cli/SKILL.md` を設置できる
- バイナリを `/usr/local/bin/` にコピーした状態でも skill 設置が機能する（repo 不要）
- 既存 13 コマンドの挙動とテストに退行が無い

## 将来拡張

- `Skills/claude-code/` を増やし `eventkit install-skill claude-code` を追加
- `--manifest` で frontmatter を上書き（version / homepage の動的差し替え）
- `eventkit install-skill openclaw --check` で `which eventkit` と TCC 状態を結果に含める
