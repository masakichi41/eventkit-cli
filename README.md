# eventkit-cli

Apple カレンダーとリマインダーを JSON で操作する macOS 用 CLI。Claude Code や OpenClaw などの AI エージェントから使うことを想定している。

## インストール

macOS 13 以降が必要。

```bash
brew install masakichi41/tap/eventkit-cli
```

## 権限

ターミナルアプリから次の 2 つを一度ずつ実行し、表示されるダイアログで許可する。

```bash
eventkit calendar list        # カレンダー
eventkit reminder-list list   # リマインダー
```

- 権限は eventkit 自身に付与される。一度許可すれば、どのターミナルやエージェントからでも使える
- 許可した後は、`eventkit` を実行できるすべてのプロセスがカレンダーとリマインダーを読み書きできる

### 権限の状態を確認する

```bash
eventkit auth status
# {"item":{"calendars":"fullAccess","reminders":"notDetermined"},"ok":true}
```

このコマンドは状態を表示するだけで、許可のダイアログは出さない。カレンダーとリマインダーの両方が `fullAccess` なら、すべての機能を使える。

| 値 | 状態 | 対処 |
|---|---|---|
| `fullAccess` | 許可済み | 不要 |
| `notDetermined` | まだ許可も拒否もしていない | 上の 2 つのコマンドを実行し、ダイアログで許可する |
| `denied` | 拒否されている | システム設定 > プライバシーとセキュリティ > カレンダー / リマインダー で eventkit をオンにする |
| `writeOnly` | カレンダーへの追加だけが許可されている | システム設定の同じ画面でフルアクセスに変更する |
| `restricted` | 端末の管理設定などで制限されている | 端末の管理者に確認する |

Claude Code のサンドボックス内では、許可済みでも `notDetermined` と表示されることがある。

### Claude Code のサンドボックスで使う

Claude Code のサンドボックスを使う場合は、settings に次の設定を追加する。

```json
{ "sandbox": { "network": { "allowMachLookup": ["com.apple.CalendarAgent", "com.apple.remindd"] } } }
```

## エージェントで使う

Skill を登録すると、「明日 14 時に会議を入れて」「今日の予定を教えて」のように話しかけるだけで使える。使うエージェントに合わせて、次のどちらか 1 つの方法で登録する。

```bash
# Claude Code
claude plugin marketplace add masakichi41/eventkit-cli
claude plugin install eventkit-cli@eventkit-cli

# OpenClaw などその他のエージェント
npx skills add masakichi41/eventkit-cli
```

Skill を更新するときは、Claude Code では `claude plugin marketplace update eventkit-cli` に続けて `claude plugin update eventkit-cli@eventkit-cli` を、その他のエージェントでは `npx skills update` を実行する。

この Skill の実行中は、`allowed-tools` の設定により、作成・変更・削除も含めて `eventkit` コマンドが確認なしで許可される。

## 直接使う

```bash
# 今日の予定とリマインダー
eventkit agenda

# 期間を指定して予定を取得
eventkit event list --start today --end tomorrow

# 予定を作成
eventkit event create --input-json '{
  "title": "会議",
  "calendarTitle": "仕事",
  "start": "2026-04-10T14:00:00+09:00",
  "end": "2026-04-10T15:00:00+09:00",
  "alarms": [{"offsetMinutes": -15}]
}'

# リマインダーを作成
eventkit reminder create --input-json '{
  "title": "牛乳を買う",
  "listTitle": "買い物",
  "dueDate": "tomorrow"
}'
```

| グループ | コマンド |
|---|---|
| `agenda` | 対象日の予定と、期限到来・期限切れのリマインダーをまとめて取得 |
| `event` | `list` / `get` / `create` / `update` / `delete` / `find-free-slots` |
| `calendar` | `list` / `get` |
| `reminder` | `list` / `get` / `create` / `update` / `complete` / `uncomplete` / `delete` |
| `reminder-list` | `list` / `get` / `create` / `delete` |
| `auth` | `status` |

成功時は `{"ok": true, ...}`、失敗時は `{"ok": false, "error": {...}}` を返す。引数と JSON の詳細は [CLI 仕様](docs/cli-spec.md) を参照。

繰り返しルールの作成・変更、サブタスク、参加者の管理には対応していない。

## 開発

Swift 5.9 以降が必要。

```bash
swift build
swift test
```

自分でビルドしたものを使う場合は、置き場所が変わっても権限を引き継げるように、実行ファイルを `eventkit.app` に入れてから、`PATH` の通った場所に symlink を置く。

```bash
swift build -c release
mkdir -p ~/Applications
scripts/make-app.sh .build/release/eventkit ~/Applications
ln -s ~/Applications/eventkit.app/Contents/MacOS/eventkit /usr/local/bin/eventkit
```

ad-hoc 署名になるため、ビルドし直すと再許可が必要になることがある。第 3 引数に署名 ID を渡すと、その ID で署名する。

- [アーキテクチャ](docs/architecture.md)
- [リリース手順](docs/RELEASING.md)
- [設計判断の記録](docs/decisions/)

## ライセンス

[MIT](LICENSE)
