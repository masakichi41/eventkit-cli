# Decision 0004: Skill 同梱と install-skill コマンドの方針

> **状態: 廃止（superseded）**。2026-10-03 に [Decision 0005](0005-skill-distribution-via-repository.md) で置き換えた。`install-skill` コマンドとリソースバンドルは削除済みで、Skill はリポジトリの `skills/eventkit-cli/` から配布している。以下は当時の判断の記録として残す。

## 背景

EventKit CLI は OpenClaw からの利用を主用途として設計しており、SKILL.md は MVP 完了時点で repo 直下に置かれている。ただし以下の課題がある。

- 既存の `/SKILL.md` は YAML frontmatter ではなく bullet list 形式のため、OpenClaw のメタデータパーサーには通らない
- ユーザーは `~/.openclaw/workspace/skills/eventkit-cli/` への配置を README から手動でやる必要がある
- 将来 Claude Code skill 等の他 runtime に展開する余地が無い

## 決定

### Skill ソースの配置

- repo 内に `Skills/openclaw/SKILL.md` を新設し、OpenClaw 用の YAML frontmatter 付き SKILL.md をここで管理する
- 既存の `/SKILL.md` は人間向け readable doc として残し、本決定の対象外とする（並行運用）
- 将来の他 runtime 対応のため `Skills/<runtime>/` の階層を採用する

理由: 既存 `/SKILL.md` は README からリンクされ docs/skill-design-notes.md でも参照されており、書き換えコストと事故リスクが高い。`Skills/<runtime>/` 階層は他 runtime（Claude Code skill / Cursor rule 等）の追加コストを最小化する。

### バイナリへの取り込み方式

- `Skills/openclaw/` を Swift Package の resources として `EventKitCLI` ターゲットへ埋め込み、`Bundle.module` から読み出す
- repo クローン無しでも `eventkit` バイナリ単体で skill 設置が完結する

理由: `cp .build/release/eventkit /usr/local/bin/eventkit` のような配布形態でも壊れないこと、また将来 Homebrew 等での配布に進むときに resource ロードの単一ソースのままで済むこと。

### サブコマンド形態

- `eventkit install-skill openclaw` を採用する
- `InstallSkillGroup` を root の subcommand に追加し、その下に runtime 別 subcommand（当面 `openclaw` のみ）を置く

理由: 将来 `eventkit install-skill claude-code` を追加するときにコマンド名が破壊的にならない。単一コマンド `install-openclaw-skill` 形では追加時に重複が発生する。

### 既定の設置先

- `~/.openclaw/workspace/skills/eventkit-cli/` をデフォルトとする
- `--dest <path>` で上書き可能。`~/` のみ `$HOME` に展開し、`~user` 形式は非対応

理由: OpenClaw の既定 workspace は `~/.openclaw/workspace/` に置かれ、その配下の `skills/<name>/SKILL.md` が skill 探索パスのうち最高優先度に該当する。ユーザーが workspace を独自配置している場合のみ `--dest` を要する。

### 上書きポリシー

- 既存ディレクトリが空でない場合は `ALREADY_EXISTS` を返す
- `--force` 指定時は SKILL.md と関連ファイルを上書きする（同梱外のファイルは温存）
- `--dry-run` 指定時は書き込まず、対象パスとファイル一覧を JSON で返す
- `--force` と `--dry-run` の併用は `INVALID_ARGUMENT`

理由: ユーザーが手動で SKILL.md を編集している可能性があるため、明示的な意思表示無しでの上書きを避ける。冪等性は `--force` で確保する。

## 追記: claude-code runtime の追加（2026-07-26）

本決定で想定していた他 runtime 対応として `eventkit install-skill claude-code` を追加した。

- Skill ソースは `Skills/claude-code/SKILL.md`。**本文は openclaw 版と共通で frontmatter のみ異なる**（本文を編集する際は両ファイルに同じ変更を入れる）
- 既定の設置先は `~/.claude/skills/eventkit-cli/`（Claude Code のパーソナルスコープ。全プロジェクトで有効、セッション再起動不要）
- frontmatter は Claude Code Agent Skills 仕様に合わせ `name` / `description` / `allowed-tools` を採用
  - `allowed-tools: "Bash(eventkit *)"` によりスキル起動中の `eventkit` 実行を事前承認し、権限プロンプトを削減する
  - Claude Code は未知の frontmatter フィールドを無視するため、openclaw 版の `metadata.openclaw` 等をそのまま流用しても動作はするが、Claude Code に無意味なフィールドを持ち込まないため frontmatter は分離した
- 上書きポリシー・`--dest` / `--force` / `--dry-run` の挙動は openclaw と共通（`SkillInstaller` を runtime 汎用化して共有）

## 影響

- `Package.swift` の `EventKitCLI` ターゲットに `resources` 設定が追加される
- `Sources/EventKitCLI/Commands/InstallSkill/` ディレクトリと 2 ファイルが新設される
- `Root.swift` の subcommands リストに `InstallSkillGroup.self` が加わる
- `README.md` の「OpenClaw Skill として使う場合」記述が `eventkit install-skill openclaw` ベースに更新される
- 既存の repo 直下 `/SKILL.md` は触らない（このため OpenClaw 用と人間用で 2 ファイル並行になる前提を受け入れる）
