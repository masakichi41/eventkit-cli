# Errors

## エラー応答の形

```json
{
  "ok": false,
  "error": {
    "code": "NOT_FOUND",
    "message": "Reminder was not found",
    "hint": "The ID may be stale. Re-run the corresponding list command to get a fresh ID.",
    "details": {}
  }
}
```

- 引数の誤り(未知のオプション、値の欠落、型違いなど)もすべてこの形で返り、`INVALID_ARGUMENT`(exit 2)になる
- `hint` は次に取るべき行動。まずこれに従う
- `details` のキー(値は文字列か文字列の配列):
  - `field`: JSON 入力の問題フィールド。`alarms[0].offsetMinutes`、バッチでは `items[2].title` の形
  - `candidateIds` / `candidateTitles`: 名前解決に失敗したときの候補。同じ index が対応する
  - `missingIds`: 複数 ID 操作で見つからなかった ID
  - `itemIndex`: バッチ作成で問題のあった要素の 0 始まりの index
  - `createdIds`: バッチ作成の保存が途中で失敗したとき、それまでに作成済みの ID
  - `status`: `PERMISSION_DENIED` のときの権限の状態(下記)

## コード一覧

| code | exit | 対処 |
|---|---|---|
| `INVALID_ARGUMENT` | 2 | 引数を見直す。名前が曖昧(同名が複数)なら `details.candidateIds` から ID 指定に切り替える。`details.missingIds` があればその ID が無効 |
| `JSON_INPUT_INVALID` | 2 | `details.field` のフィールドだけ直して再実行する |
| `DATE_RANGE_INVALID` | 2 | `start` が `end` 以降になっている。期間を見直す |
| `PERMISSION_DENIED` | 3 | 再試行しない。下の「権限エラー」に従ってユーザーに案内する |
| `NOT_FOUND` | 4 | ID が古い → `list` で取り直す。`--list-id` / `--calendar-id` の ID が存在しないか用途違い → `list` で正しい ID を取る。名前解決の失敗 → `details.candidateTitles` から選び直す |
| `SOURCE_NOT_WRITABLE` | 5 | 読み取り専用のリスト / カレンダーに書こうとしている。`--writable-only` の一覧から選び直す |
| `SAVE_FAILED` | 5 | EventKit の保存失敗。一時的なら 1 回だけ再試行し(create なら `--if-duplicate skip` を付ける)、続くならユーザーに報告する。バッチ途中の失敗では `details.createdIds` を見て残りだけ作り直す |
| `IO_FAILED` | 5 | ファイルの読み書きに失敗した。`message` と `details` を確認し、パスや権限の問題ならユーザーに報告する |
| `UNSUPPORTED_FEATURE` | 6 | 仕様上の対象外(reminder の繰り返しルールなど)。代わりの手段を提案する |
| `ALREADY_EXISTS` | 7 | 作ろうとした対象が既にある。既存のものを使うか、ユーザーに確認する |
| `INTERNAL_ERROR` | 1 | 想定外のエラー。同じ操作を何度も繰り返さず、`message` を添えてユーザーに報告する |

## 権限エラー (PERMISSION_DENIED)

Calendars / Reminders の権限は eventkit ではなく、eventkit を起動したアプリ(Terminal、iTerm2、Ghostty など)に付与される。システム設定の一覧にも eventkit ではなくそのアプリが出る。

`PERMISSION_DENIED` が返ったら:

1. **再試行を繰り返さない**。設定が変わらない限り結果は同じ
2. `error.hint` の内容をユーザーにそのまま伝える
3. `details.status` に応じて補足する

| `details.status` | 状態 | ユーザーへの案内 |
|---|---|---|
| `denied` | 拒否されている | システム設定 > プライバシーとセキュリティ > カレンダー / リマインダー で、eventkit を起動しているアプリをオンにする |
| `restricted` | 構成プロファイルやペアレンタルコントロールで制限されている | ユーザー自身では変えられない。管理者に確認してもらう |
| `writeOnly` | カレンダーが「予定の追加のみ」になっている | 同じ設定画面で「フルアクセス」に変えてもらう |
| `notGranted` | まだ許可されていない | ターミナルアプリから `eventkit calendar list` と `eventkit reminder-list list` を一度実行して、出てきたダイアログで許可してもらう。SSH や launchd 経由などダイアログが出ない環境では、普段使うターミナルアプリから実行してもらう |
| `sandboxBlocked` | Claude Code のサンドボックスが EventKit への接続を止めている | 下の設定のどちらかを追加してもらう |

### sandboxBlocked のときの設定(Claude Code)

ユーザーの Claude Code の settings(`~/.claude/settings.json` やプロジェクトの `.claude/settings.json`)に、次のどちらかを追加するよう案内する。設定ファイルはユーザーの了承なしに書き換えない。

EventKit のサービスへの接続だけを許可する:

```json
{
  "sandbox": {
    "network": {
      "allowMachLookup": ["com.apple.CalendarAgent", "com.apple.remindd"]
    }
  }
}
```

eventkit をサンドボックスの外で実行する:

```json
{
  "sandbox": {
    "excludedCommands": ["eventkit *"]
  }
}
```

設定が反映されない場合は Claude Code のセッションを再起動してもらう。
