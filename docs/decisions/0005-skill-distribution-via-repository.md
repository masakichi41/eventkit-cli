# Decision 0005: install-skill を廃止し、Skill をリポジトリから配布する

- 日付: 2026-10-03
- 状態: 採用
- 置き換える決定: [0004 Skill 同梱と install-skill コマンドの方針](0004-skill-install.md)

## 背景

0004 では Skill をバイナリのリソースバンドルに埋め込み、`eventkit install-skill <runtime>` で設置する方式を採った。運用してみて次の問題が出た。

- 同じ本文の SKILL.md を runtime ごとに 2 本持つことになり、編集のたびに両方へ同じ変更を入れる必要があった
- Skill を直すたびにバイナリの再ビルドとリリース、利用者側の `install-skill --force` が要る。Skill の更新がリリースに縛られる
- リソースバンドルを `Bundle.module` で解決するため、Formula は `libexec` に置いて `bin` から symlink を張る必要があり、ソースビルドでもバンドルをバイナリの隣に置く手順が要った
- 各エージェントには既に Skill の配布手段がある。Claude Code の plugin marketplace、多数のエージェントに対応した `npx skills add`（vercel-labs/skills）、OpenClaw の `openclaw skills install`。CLI 側で設置先や上書きポリシーを独自に持つ理由が薄い
- OpenClaw 版の frontmatter に `os: ["macos"]` という誤り(正しくは `darwin`)があり、Skill が OpenClaw のプロンプトに載っていなかった。埋め込み方式ではこの種の修正もリリース待ちになる

## 決定

### install-skill の廃止

- `eventkit install-skill` コマンド、`SkillInstaller` / `SkillRuntime` / `SkillDestResolver`、`Package.swift` の `resources` 指定、`Sources/EventKitCLI/Skills/` を削除する
- バイナリはリソースバンドルを持たない単一ファイルになる。Formula は `bin.install "eventkit"` で直接置く

### Skill は 1 本にまとめてリポジトリに置く

- 置き場所は `skills/eventkit-cli/SKILL.md`。AgentSkills 仕様に合わせ、`name` は親ディレクトリ名 `eventkit-cli` と一致させる
- 本文は 500 行未満の推奨に従って短くし、詳細(recipes / field-reference / errors)は `skills/eventkit-cli/references/*.md` に分ける
- frontmatter は Claude Code、OpenClaw、claude.ai へのアップロードのいずれでも有効な形にする
  - `name` / `description`(1 行、160 文字未満)/ `allowed-tools: "Bash(eventkit *)"` / `compatibility` / `metadata.openclaw`
  - claude.ai / API のアップロードで拒否されるため、トップレベルに `homepage` / `version` / `emoji` を置かない。OpenClaw 向けの `emoji` / `homepage` / `os: ["darwin"]` / `requires.bins` / brew の install spec は `metadata.openclaw` の下に置く
  - Claude Code は `metadata` を無視し、OpenClaw は `allowed-tools` / `compatibility` を無視するので、1 本で両方に効く
- リポジトリ直下の人間向け `SKILL.md`(frontmatter なし)は削除する。直下に `SKILL.md` があると `npx skills` や OpenClaw の git / ローカルインストールが誤って拾うため。内容は Skill と `docs/cli-spec.md` に含まれている

### 配布経路

配布元はすべて同じ `skills/eventkit-cli/`。

| 経路 | 対象 | 利用者の操作 |
|---|---|---|
| Claude Code plugin marketplace | Claude Code | `claude plugin marketplace add masakichi41/eventkit-cli` → `claude plugin install eventkit-cli@eventkit-cli` |
| `npx skills add` | Claude Code、OpenClaw を含む多数のエージェント | `npx skills add masakichi41/eventkit-cli` |
| OpenClaw CLI | OpenClaw | クローンして `openclaw skills install ./eventkit-cli/skills/eventkit-cli --global` |

- marketplace はこのリポジトリ自身。`.claude-plugin/marketplace.json` に plugin `eventkit-cli`(source `"./"`)を 1 件置き、`.claude-plugin/plugin.json` には表示用のメタデータだけを書く
- plugin の `version` は marketplace.json にも plugin.json にも書かない。書くと、その文字列を変えるまで push しても利用者に届かない。未指定なら commit SHA がバージョンになる
- OpenClaw の `openclaw skills install git:<owner>/<repo>` はリポジトリ直下の `SKILL.md` を前提にしているため、このレイアウトでは使えない。OpenClaw には `npx skills add` か、クローンしたディレクトリからのローカルインストールを案内する
- ClawHub には当面公開しない

理由: Skill の更新をリリースから切り離し、編集対象を 1 ファイルにするため。各エージェントの標準の配布手段に乗れば、設置先や上書きポリシー、更新の仕組みを CLI 側で持たずに済む。

## 影響

- `eventkit install-skill` を使っていた利用者は、配布経路のどれかで入れ直す必要がある。旧版のファイルは自動では消えない
  - `~/.claude/skills/eventkit-cli/` が残ると、Claude Code で plugin 版と二重に読み込まれる
  - `~/.openclaw/workspace/skills/eventkit-cli/` が残ると、OpenClaw ではワークスペースの Skill が優先されて新しい版が隠れる(旧版は `os` の誤りでそもそもプロンプトに載らない)
- README のインストール手順、Formula の caveats、`docs/RELEASING.md` を新しい経路に合わせて書き換える
- 0004 は本決定で置き換えられる(superseded)
- `IO_FAILED` / `ALREADY_EXISTS` を返していたのは install-skill だけだったので、現時点の CLI ではこの 2 つのコードはほぼ使われない。エラーコードとしては残す
