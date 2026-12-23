# EventKit CLI 仕様

## 目的

この CLI は人間の対話操作ではなく、AI エージェントから安定して呼び出されることを最優先に設計する。
そのため、出力は JSON のみ、変更系は ID 指定前提、`create` / `update` は JSON 入力前提とする。

## 設計原則

- トップレベルの資源は `reminder` / `reminder-list` / `calendar` / `event` の 4 つに限定する
- 出力は常に JSON object を返す
- `create` / `update` は JSON のみ受け付ける
- 変更系コマンドは必ず単一 ID を受け取る
- `list` は検索機能を統合し、複数条件の filter を受け付ける
- 日時は入力・出力ともに ISO 8601 固定とする
- 対話プロンプトは一切出さない

## リソース ID 方針

| 資源 | CLI 上の `id` | EventKit 側の識別子 |
|------|---------------|---------------------|
| reminder | reminder ID | `calendarItemIdentifier` |
| event | event ID | `calendarItemIdentifier`（繰り返しイベントではシリーズ共通。オカレンス特定には `occurrenceDate` を併用） |
| reminder-list | reminder list ID | `calendarIdentifier` |
| calendar | calendar ID | `calendarIdentifier` |
| source | source ID | `sourceIdentifier` |

AI は原則として次の流れで利用する。

1. `list` で候補と ID を取得する
2. 対象の `id` を確定する
3. `get` または変更系コマンドを呼ぶ

**ID の安定性に関する注意:**
`calendarItemIdentifier` / `calendarIdentifier` は iCloud 同期やアイテムの移動により変わることがある。変更操作の前に `list` / `get` で ID の有効性を確認すること。`NOT_FOUND` が返った場合は ID が失効した可能性があるため、`list` で再取得する。

## グローバル仕様

### 出力 envelope

成功時:

```json
{
  "ok": true,
  "item": {}
}
```

一覧成功時:

```json
{
  "ok": true,
  "items": [],
  "count": 0,
  "hasMore": false
}
```

- `count`: フィルタ条件に合致する総件数（`limit` / `offset` 適用前）
- `hasMore`: `offset + items.length < count` のとき `true`

`hasMore` は `--limit` / `--offset` をサポートするコマンド（`reminder list`, `event list`）のみ含む。`reminder-list list` / `calendar list` は全件返却のため `hasMore` を含まない。

値が無いフィールド（`dueDate` なし、`notes` なし、`location` なし等）は `null` ではなく**キーごと省略**される。読む側は「キーが無い = 値なし」として扱うこと。

削除成功時:

```json
{
  "ok": true,
  "deletedId": "...",
  "deletedItem": {}
}
```

- `deletedItem`: 削除直前のアイテムスナップショット（`get` と同じ DetailDTO）。スナップショット取得に失敗した場合でも、削除自体が成功していれば `ok: true` を返し `deletedItem` は省略される

失敗時:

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

- `hint`: 省略可。AI エージェントがそのまま実行できる復旧手順の文。**全エラーに付くわけではない**。`PERMISSION_DENIED` / `NOT_FOUND` / `SOURCE_NOT_WRITABLE` / `DATE_RANGE_INVALID` / `SAVE_FAILED` / `JSON_INPUT_INVALID` はコードごとの既定 hint を持ち、状況が分かる場合はより具体的な文に差し替わる（例: `NOT_FOUND` は「ID が失効した可能性があるので list で取り直す」、`SOURCE_NOT_WRITABLE` は「`--writable-only` で書き込み可能な対象を選ぶ」）。`INVALID_ARGUMENT` / `IO_FAILED` / `ALREADY_EXISTS` / `INTERNAL_ERROR` は既定 hint を持たず、呼び出し箇所が hint を付けた場合のみ出る（引数の parse エラー、名前解決の失敗、`--input-file` の読み込み失敗など）
- `details`: 省略可。各値は文字列または文字列配列。状況別に次のキーが入る:
  - `field`: JSON 入力の問題フィールド名（ドット区切り。配列は `alarms[0].offsetMinutes` 形式。バッチ入力では `items[2].title` のように位置を含む）。JSON デコードエラー（型違い・必須欠落・null 不可）と `update` の `"title": null`、`alarms` の検証エラー（`alarms[N]`: `offsetMinutes` / `absoluteDate` の指定誤り、`alarms`: reminder の相対アラームに時刻付きの期限が無い）で付く。`priority` / `location.proximity` の不正値は `INVALID_ARGUMENT` になり、`field` は付かない
  - `option`: 引数エラーの対象オプション（例: `--id`、`--if-duplicate`、`--limit`、`--dedupe-key`）
  - `argument`: 未知のサブコマンドや余分な位置引数（`Unexpected argument 'x'` の `x`）
  - `candidateIds` / `candidateTitles`: 名前解決（`listTitle` / `calendarTitle` / `--list-title` / `--calendar-title`）や ID フィルタ（`--list-id` / `--calendar-id`）の失敗時の候補。並行する 2 配列で、同じ index が対応する
  - `missingIds`: 複数 ID 操作（`reminder complete` / `uncomplete` の複数 `--id`）や ID フィルタで見つからなかった ID
  - `listId` / `calendarId`: 書き込み先として見つからなかった ID
  - `itemIndex`: バッチ作成で問題のあったアイテムの 0-based index
  - `createdIds`: バッチ save が途中で失敗したときに、その時点までに作成済みだった ID
  - `status`: `PERMISSION_DENIED` の原因（後述「権限エラー」）
  - `path`: 読めなかった `--input-file` のパス

JSON デコードエラーは具体化されており、`message` は「Missing required field: title」「Field 'x' has wrong type (expected String)」「Field 'x' must not be null (expected String)」のような形で返る。`priority` の不正値はデコードではなく値の検証で弾かれ、`INVALID_ARGUMENT`（`Priority must be one of: none, low, medium, high`）になる。

JSON 入力の未知のキーはエラーにならず無視される。

### 引数エラー

引数の誤りもすべて JSON envelope（`INVALID_ARGUMENT`、終了コード 2）で返す。必須オプションの欠落、未知のオプション、選択肢外の値（`--if-duplicate nope` 等）、未知のサブコマンド、`--limit` / `--offset` の負値、`complete` / `uncomplete` の `--id` 欠落が対象。`message` には引数パーサのメッセージがそのまま入り、`details.option`（または `details.argument`）で対象を示す。

```json
{"ok": false, "error": {"code": "INVALID_ARGUMENT", "message": "Missing expected argument '--id <id>'", "details": {"option": "--id"}, "hint": "Run the command with --help to see its options."}}
```

`--help`、`--version`、サブコマンドの help（`eventkit reminder` のようにサブコマンド無しでグループを呼んだ場合を含む）は例外で、従来どおりテキストを出力して終了コード 0 で終わる。

### 権限エラー

`PERMISSION_DENIED`（終了コード 3）には `details.status` が付く。

| `status` | 意味 |
|----------|------|
| `denied` | eventkit のアクセスが OFF |
| `restricted` | MDM / スクリーンタイム等のポリシーで制限されている |
| `writeOnly` | カレンダーが「イベントの追加のみ」許可。フルアクセスが必要 |
| `notGranted` | 権限を要求したが許可されなかった。ダイアログを出せなかった可能性が高い（非対話のエージェント、SSH 等） |
| `sandboxBlocked` | サンドボックスが `com.apple.CalendarAgent` / `com.apple.remindd` への XPC 接続（mach-lookup）を遮断した |

- 権限は、起動元のアプリではなく eventkit 自身に付与される。System Settings > Privacy & Security > Calendars / Reminders で eventkit を ON にする。許可ダイアログを出すには、ターミナルアプリから直接一度実行する
- `sandboxBlocked` は権限自体は付与済みのこともある（サンドボックス内では権限要求前の状態が「未決定」に見える）。Claude Code の場合は settings の `sandbox.network.allowMachLookup` に `["com.apple.CalendarAgent","com.apple.remindd"]` を追加するか、`sandbox.excludedCommands` に `"eventkit *"` を入れる
- `hint` には状態ごとの具体的な手順が入る

### 終了コード

| 終了コード | 意味 |
|-----------|------|
| 0 | 成功 |
| 2 | 引数または JSON 入力が不正 |
| 3 | 権限不足または権限拒否 |
| 4 | 対象が存在しない |
| 5 | 保存失敗・書き込み不可・I/O 失敗 |
| 6 | 未対応機能または実行不可 |
| 7 | 既に存在する |
| 1 | その他の内部エラー |

### 共通エラーコード

- `INVALID_ARGUMENT`
- `JSON_INPUT_INVALID`
- `PERMISSION_DENIED`
- `NOT_FOUND` — ID が失効した可能性がある場合、`list` で再取得を推奨
- `ALREADY_EXISTS`
- `SOURCE_NOT_WRITABLE`
- `DATE_RANGE_INVALID`
- `SAVE_FAILED`
- `IO_FAILED` — `--input-file` を読めない場合など
- `UNSUPPORTED_FEATURE` — 予約済み。現状どのコマンドも返さない（JSON の未知キーは無視される）
- `INTERNAL_ERROR`

### 日時の扱い

- 入力: ISO 8601 でオフセット付き必須（例: `2026-04-07T18:00:00+09:00`）。オフセットなしは `INVALID_ARGUMENT`
- 出力: システムのローカルタイムゾーンにオフセット付きで返す
- オフセット付き ISO 8601 は**絶対時刻**を表す。`get` の出力をそのまま `update` の入力に使っても時刻は変わらない
- 日付のみ形式 (`YYYY-MM-DD`) は以下の場合に使用する:
  - 終日イベントの `start` / `end`
  - 終日イベントの `--occurrence-date`
  - リマインダーの `dueDate`（時刻なし期限。EventKit の `dueDateComponents` に年月日のみセット）
- `timeZone`（IANA 名）フィールドは v1 では含めない。recurrence サポート時に追加予定

### 相対日付トークン

絶対 ISO 8601 の代わりに、相対日付トークンを使える箇所がある。AI エージェントの「現在日時」の認識がずれていても、CLI 側がマシンの実時刻を基準に解決するための仕組み。

トークン（大文字小文字は区別しない、前後の空白は無視）:

| トークン | 意味 |
|---------|------|
| `today` / `tomorrow` / `yesterday` | システムローカルの当日 / 翌日 / 前日の 00:00（日境界） |
| `+Nd` / `-Nd` | now ± N×24 時間（N は正の整数） |
| `+Nh` / `-Nh` | now ± N 時間（N は正の整数） |

使える場所:

- `event list` / `event find-free-slots` の `--start` / `--end`
- `reminder list` の `--due-start` / `--due-end`
- JSON 入力の `dueDate`（reminder）、`start` / `end`（event）

負のトークンは空白区切りでも `=` 区切りでも渡せる（`--start -30d` / `--start=-30d`）。

意味論:

- 日付系トークン（`today` / `tomorrow` / `yesterday`）はローカル日境界 00:00 として解決される
- `+Nd` / `-Nd` は now を基準にした連続オフセット（now ± N×24h）。`+Nh` / `-Nh` は now ± N 時間
- JSON 入力の `dueDate`（reminder）と `start` / `end`（event）では、`today` 等や `+Nd` は **日付**（date-only）として解決される
- event の `start` / `end` の `+Nh` / `-Nh` は時刻付き instant として解決される（時間指定イベントになる）。reminder の `dueDate` に `+Nh` / `-Nh` を渡すと `INVALID_ARGUMENT`

相対トークンを使った `list` 系コマンドの応答には、解決後の絶対時刻を示す `resolvedRange` が付く（詳細は各コマンドの節を参照）。

### JSON 入力の渡し方

`create` / `update` は次のいずれか一つで JSON を受け取る。

- `--input-json '<json>'`
- `--input-file /path/to/input.json`
- `--input-stdin`（stdin から読む）

3 つのうちいずれか 1 つを必須とする。複数指定、または未指定の場合は `INVALID_ARGUMENT` とする。`--input-file` のファイルを読めない場合は `IO_FAILED`（終了コード 5、`details.path` 付き）。

### 値の更新ルール

- `update` で未指定のフィールドは変更しない
- `update` で `null` を渡したフィールドは値をクリアする。ただしクリアできないフィールド（`title`、`listId` / `listTitle`、`calendarId` / `calendarTitle`、event の `start` / `end`）に `null` を渡すと `INVALID_ARGUMENT`
- `update` で配列を渡したフィールドは全置換する
- 完了状態の変更は専用コマンドで扱い、`update` では扱わない

### 名前による対象指定

ID を取得する discovery 往復を省くため、書き込み先や `list` フィルタをタイトル名で指定できる。

- `create` / `update` の JSON: `listTitle`（reminder）/ `calendarTitle`（event）。それぞれ `listId` / `calendarId` と**排他**（両方指定は `INVALID_ARGUMENT`）。`create` では ID 系・タイトル系のどちらか一方が**必須**（両方なしも `INVALID_ARGUMENT`）
- `list` フィルタ: `reminder list --list-title <t>` / `event list --calendar-title <t>` / `event find-free-slots --calendar-title <t>`（いずれも繰り返し指定可）

解決ルール:

- 書き込み可能なリスト / カレンダーから、大文字小文字を無視した完全一致（前後空白は trim）で照合する
- 0 件 → `NOT_FOUND` + `details.candidateIds` / `details.candidateTitles`
- create / update（書き込み先）で同名が複数 → `INVALID_ARGUMENT` + 同 `details`
- `list` フィルタでは同名が複数あっても全部マッチする。0 件のときのみ `NOT_FOUND` + candidates

ID による指定も用途ごとに検証する:

- 書き込み先の `listId` は reminder list、`calendarId` は event カレンダーの ID でなければならない。用途違いの ID（`calendar list` の ID を `listId` に渡す等）や未知の ID は `NOT_FOUND`（`details.listId` / `details.calendarId` 付き）
- `--list-id` / `--calendar-id` フィルタ（`reminder list` / `event list` / `event find-free-slots` / `agenda`）に未知または用途違いの ID が 1 つでも含まれると `NOT_FOUND`（`details.missingIds` と candidates 付き）。未知の ID を黙って捨てることはない

### 重複ガード

`reminder create` / `event create` は `--if-duplicate <warn|skip>`（デフォルト `warn`）を受け付ける。意図しない二重作成を避け、AI エージェントがタイムアウト後などに作成をリトライしても複製を生まないための仕組み。

重複判定:

- reminder: 同一リスト内の **open** で、同一 `title`（trim + 大文字小文字無視）かつ同一 `dueDate`（両方 nil も一致とみなす。date-only と datetime は別物として扱う）
- event: 同一カレンダーで、同一 `title`、かつ同一 `start` / `end`
- `--dedupe-key <key>` を指定した場合は上の判定を使わず、`notes` にキーを持つものを重複とみなす（下記「出典キー」）

挙動:

- `warn`: 通常どおり作成し、応答に `"warning": {"code": "DUPLICATE_SUSPECTED", "duplicateOf": "<既存ID>", "message": "..."}` を付与する
- `skip`: 作成せず既存アイテムを `item` として返し、`"skipped": true` と上記 `warning` を付与する。終了コードは 0
- 重複が無い場合の応答は従来とバイト単位で同一（`warning` / `skipped` は出ない）
- バッチ作成（`items`）では重複チェックをしない（`warning` も付かない）。バッチとの併用で `skip` または `--dedupe-key` を指定すると `INVALID_ARGUMENT`

#### 出典キー（`--dedupe-key`）

`reminder create` / `event create` は `--dedupe-key <key>` を受け付ける。外部の課題やメールなど、出典の ID で同一性を決めたいときに使う（例: `src:portal-12345`）。タイトルの表記ゆれや締切の変更があっても、同じ出典を二重に登録しない。

- 判定対象:
  - reminder: すべてのリマインダーリストの **open** なリマインダー
  - event: すべてのカレンダーで、新しい `start` の前後 365 日以内に始まるイベント（EventKit の述語は 4 年が上限のため範囲を区切る）
- 一致条件: `notes` を空白で区切ったトークンのいずれかがキーと完全一致（大文字小文字を区別）
- 作成時は `notes` の末尾にキーを段落として追記する（既に含まれていれば追記しない）。reminder の `tags` はその後ろに付く
- キーは前後の空白を除いたうえで、空・空白を含む・`#` を含むものを `INVALID_ARGUMENT`（`details.option: "--dedupe-key"`）にする
- `warning.message` はキーによる一致であることを示す文言になる。`warn` / `skip` の挙動は通常の重複ガードと同じ

## コマンド一覧

```txt
eventkit reminder list
eventkit reminder get
eventkit reminder create
eventkit reminder update
eventkit reminder complete
eventkit reminder uncomplete
eventkit reminder delete

eventkit reminder-list list
eventkit reminder-list get
eventkit reminder-list create
eventkit reminder-list delete

eventkit calendar list
eventkit calendar get

eventkit event list
eventkit event get
eventkit event create
eventkit event update
eventkit event delete
eventkit event find-free-slots

eventkit agenda

eventkit auth status
```

各コマンドの引数・入出力は以降の節を正とする。実装済み / 対象外の整理は末尾の「実装状況と対象外」を参照。

## Reminder

### `eventkit reminder list`

用途:
リマインダーの一覧取得と検索。

主な引数:

- `--list-id <id>`: 対象 list を絞る。複数指定可。未知の ID（event カレンダーの ID を含む）があれば `NOT_FOUND`
- `--list-title <title>`: 対象 list をタイトル名で絞る（大文字小文字無視の完全一致）。複数指定可。同名が複数あれば全部マッチ、0 件なら `NOT_FOUND` + candidates。`--list-id` と併用可（両者の和集合）
- `--status <open|completed|all>`: デフォルトは `open`
- `--query <text>`: タイトル、メモ、URL を対象に大文字小文字区別なしの部分一致検索（OR）
- `--priority <none|low|medium|high>`: 複数指定可
- `--tag <tag>`: タグ名でフィルタ。複数指定すると AND マッチ。`#` は付けない（例: `--tag shopping`）
- `--due-start <iso8601>`: この時刻以降（含む）。due なしのリマインダーは除外される。日付のみ `dueDate` は当日 `00:00:00`（システムローカル TZ）として比較。相対日付トークン（`today` / `+3d` / `-7d` 等）も可
- `--due-end <iso8601>`: この時刻より前（**含まない**）。due なしのリマインダーは除外される。日付のみ `dueDate` は当日 `00:00:00`（システムローカル TZ）として比較。相対日付トークンも可

`--due-start` / `--due-end` は `event list` / `agenda` と同じ半開区間 `[start, end)`。`--due-start today --due-end tomorrow` は今日が期限のものだけを返す（明日が期限の date-only リマインダーは明日 00:00 として比較されるため、終端ちょうどで除外される）。
- `--limit <n>`: デフォルト 10
- `--offset <n>`: デフォルト 0

ソート順: `dueDate` 昇順。due なしのリマインダーは末尾。

`--due-start` / `--due-end` に相対トークンを使った場合、応答に解決後の絶対時刻を示す `resolvedRange` が付く。指定した側のみ含まれる（例: `--due-start today` だけなら `{"resolvedRange": {"start": "..."}}` で、`end` キーは省略される）。相対トークンを使わなければ `resolvedRange` は出ない。

返却:

```json
{
  "ok": true,
  "items": [
    {
      "id": "REMINDER_ID",
      "title": "牛乳を買う",
      "status": "open",
      "priority": "medium",
      "dueDate": "2026-04-07T18:00:00+09:00",
      "list": {
        "id": "LIST_ID",
        "title": "Inbox"
      }
    }
  ],
  "count": 1,
  "hasMore": false
}
```

`status` のデフォルトを `open` にする理由は、AI 利用時の大半が未完了タスクの探索であり、完了済みを省くことでノイズとトークン消費を抑えられるため。

### `eventkit reminder get`

主な引数:

- `--id <id>`

返却:

```json
{
  "ok": true,
  "item": {
    "id": "REMINDER_ID",
    "title": "牛乳を買う",
    "status": "open",
    "priority": "medium",
    "dueDate": "2026-04-07T18:00:00+09:00",
    "hasDueTime": true,
    "notes": "駅前の店で買う\n\n#shopping #home",
    "tags": ["shopping", "home"],
    "location": {
      "title": "スーパー",
      "latitude": 35.6895,
      "longitude": 139.6917,
      "radius": 100,
      "proximity": "enter"
    },
    "list": {
      "id": "LIST_ID",
      "title": "Inbox"
    }
  }
}
```

- 未完了なので `completedAt` が、URL が無いので `url` が省略されている（値の無いフィールドはキーごと省略される）
- `tags` は `notes` 内の `#xxx` トークンをパースした結果。EventKit 公開 API にタグは存在しないため、`notes` 末尾の `#shopping #home` 形式で永続化している。Apple Reminders アプリの「本物のタグ」とは連動しない
- `location` は位置ベースのリマインダー（geofence）が設定されている場合のみ返る
- `alarms` は時刻のアラームがある場合のみ返る。各要素は `{"offsetMinutes": N}`（`dueDate` 基準の相対）か `{"absoluteDate": "<ISO 8601>"}`（絶対時刻）のどちらか。geofence のアラームは `location` 側に出て、`alarms` には含めない。Reminders アプリで期限時刻を付けたリマインダーは、期限ちょうどの通知を `absoluteDate` のアラームとして持つ。並び順は保証しない

### `eventkit reminder create`

主な引数:

- `--input-json '<json>'` または `--input-file <path>` または `--input-stdin`
- `--if-duplicate <warn|skip>`: 重複（同リスト内 open・同 title・同 dueDate）検出時の挙動。デフォルト `warn`。詳細はグローバル仕様「重複ガード」を参照
- `--dedupe-key <key>`: 重複の判定を出典キーで行う。詳細はグローバル仕様「出典キー」を参照

入力 JSON:

```json
{
  "title": "牛乳を買う",
  "listId": "LIST_ID",
  "dueDate": "2026-04-07T18:00:00+09:00",
  "notes": "駅前の店で買う",
  "priority": "medium",
  "url": "https://example.com",
  "tags": ["shopping", "home"],
  "alarms": [{"offsetMinutes": -60}, {"absoluteDate": "2026-04-06T21:00:00+09:00"}],
  "location": {
    "title": "スーパー",
    "latitude": 35.6895,
    "longitude": 139.6917,
    "radius": 100,
    "proximity": "enter"
  }
}
```

- `listId` の代わりに `listTitle`（書き込み可能なリスト名・大文字小文字無視の完全一致）も使える。`listId` / `listTitle` は排他で、どちらか一方が必須（グローバル仕様「名前による対象指定」を参照）
- `tags`: 省略可。指定すると `notes` に `#tag1 #tag2` 形式で付与される。`notes` 内の既存 `#xxx` は先に削除されて置き換わる
- `location`: 省略可。位置ベースのリマインダー（geofence）を作る。`proximity` は `"enter"` か `"leave"` のいずれかが必須（欠落・不正値は `INVALID_ARGUMENT`。`details.field` は付かない）
- `alarms`: 省略可。時刻のアラーム。各要素は `offsetMinutes`（`dueDate` 基準の分。負の値が「N 分前」）か `absoluteDate`（オフセット付き ISO 8601、または時刻の文脈の相対トークン）のどちらか一方だけを持つ。両方・どちらも無しは `INVALID_ARGUMENT`（`details.field: "alarms[N]"`）。`offsetMinutes` を含むのに `dueDate` が時刻付きでない（date-only・未指定）場合は `INVALID_ARGUMENT`（`details.field: "alarms"`、`hint` 付き）。相対アラームは EventKit の `relativeOffset` として保存され、Reminders 側で期限からの相対として扱われる（期限を変えると通知時刻も動く）
- `priority`: `none` / `low` / `medium` / `high`。それ以外は `INVALID_ARGUMENT`（`details.field` は付かない）

リスト名指定での最小入力（discovery 往復が不要）:

```json
{
  "title": "牛乳を買う",
  "listTitle": "買い物"
}
```

日付のみ期限の入力 JSON:

```json
{
  "title": "レポートを提出する",
  "listId": "LIST_ID",
  "dueDate": "2026-04-07",
  "priority": "high"
}
```

`dueDate` が `YYYY-MM-DD` の場合は時刻なし期限として扱う。`YYYY-MM-DDTHH:MM:SS±HH:MM` の場合は時刻付き期限。相対日付トークン（`today` / `tomorrow` / `yesterday` / `+Nd`）も使え、相対トークンは常に date-only 期限として解決される。

#### バッチ作成

トップレベルに `items` 配列を持たせると、1 回の呼び出しで複数のリマインダーを作成できる（1〜50 件）。`items` キーの有無で単一 / バッチを判定する（単一形式は完全に後方互換）。

```json
{
  "items": [
    {"title": "卵", "listTitle": "買い物"},
    {"title": "牛乳", "listTitle": "買い物"}
  ]
}
```

- 各要素は単一作成と同じフィールドを取る
- **検証先行 / 検証成功時アトミック**: 全件を先に検証し、1 件でも不正なら何も作成せず `INVALID_ARGUMENT` を返す（`message` は `items[N]: <理由>`、`details.itemIndex` に該当 index）
- save フェーズは EventKit にトランザクションが無いためベストエフォート。途中で save が失敗した場合は `SAVE_FAILED` + `details.createdIds`（その時点までに作成済みの ID）
- 応答は `{"ok": true, "items": [...], "count": N}` 形式（後述）
- `--if-duplicate skip` とバッチ `items` の併用は `INVALID_ARGUMENT`。`event create` のバッチは非対応

必須:

- `title`
- `listId` または `listTitle`（いずれか一方）

返却:

- 単一作成: 変更後の DetailDTO を `{"ok": true, "item": {...}}` 形式で返す
- バッチ作成: `{"ok": true, "items": [...], "count": N}` 形式で返す
- 重複検出時は `warning` / `skipped` が付く（グローバル仕様「重複ガード」を参照）

### `eventkit reminder update`

主な引数:

- `--id <id>`
- `--input-json '<json>'` または `--input-file <path>` または `--input-stdin`

入力 JSON:

```json
{
  "title": "牛乳と卵を買う",
  "dueDate": null,
  "notes": "ドラッグストアでも可",
  "priority": "high",
  "url": null,
  "listId": "NEW_LIST_ID",
  "tags": ["shopping"],
  "alarms": [{"offsetMinutes": -180}],
  "location": null
}
```

- `title`: `null` は `INVALID_ARGUMENT`（`details.field: "title"`）。タイトルはクリアできない
- `listId` の代わりに `listTitle`（書き込み可能なリスト名・大文字小文字無視の完全一致）でも移動先を指定できる。`listId` / `listTitle` は排他。どちらも `null` を渡すとエラー（移動先リストはクリアできない）
- `dueDate`: 相対日付トークン（`today` / `tomorrow` / `yesterday` / `+Nd`）も使える（相対は date-only 期限として解決）
- `tags`: 省略すると既存タグを保持。`[]` で全タグを削除、`null` で全タグを削除（どちらも同じ結果）。値を渡すと全置換
- `location`: 省略すると既存の位置アラームを保持。`null` で削除、値を渡すと置換
- `alarms`: 省略すると既存の時刻アラームを保持。`[]` / `null` で全削除、値を渡すと時刻アラームを全置換（geofence には影響しない）。`alarms` か `dueDate` を指定した update では、適用後に相対アラームが残るのに `dueDate` が時刻付きでなければ `INVALID_ARGUMENT`（例: 相対アラームを持つリマインダーの `dueDate` を date-only にする場合は `"alarms": null` も渡す）。どちらも指定しない update ではこの検査をしない
- `notes` と `tags` を同時指定した場合、`notes` の本文 + `tags` の末尾付与で再正規化される。`notes` に `#xxx` が混ざっていても、`tags` 側が優先される

返却:

成功時は変更後の DetailDTO を `{"ok": true, "item": {...}}` 形式で返す。

### `eventkit reminder complete`

用途:
リマインダーを完了にする。複数同時完了に対応。

主な引数:

- `--id <id>`: 複数指定可（繰り返し指定）。重複 ID は順序を保ったまま除去される

複数 ID を渡した場合の挙動:

- 全 ID を先に解決し、1 つでも見つからなければ何も変更せず `NOT_FOUND` + `details.missingIds`
- 重複除去後に distinct が 1 件なら従来どおり `{"ok": true, "item": {...}}` 形式、2 件以上なら `{"ok": true, "items": [...], "count": N}` 形式で返す

返却:

成功時は変更後の DetailDTO を返す（件数により item / items 形式）。

### `eventkit reminder uncomplete`

用途:
リマインダーを未完了に戻す。`reminder complete` と同じく複数 `--id`・重複除去・アトミック解決・件数による応答形式の切り替えに対応する。

主な引数:

- `--id <id>`: 複数指定可

返却:

成功時は変更後の DetailDTO を返す（件数により item / items 形式）。

### `eventkit reminder delete`

主な引数:

- `--id <id>`

返却:

`{"ok": true, "deletedId": "...", "deletedItem": {...}}`。`deletedItem` は削除直前の DetailDTO スナップショット（取得失敗時は省略されるが削除成功なら `ok: true`）。

## Reminder List

### `eventkit reminder-list list`

用途:
リマインダー list 一覧の取得。後続の `create` に必要な source 情報の発見もここに統合する。

主な引数:

- `--include-sources`: 利用可能な source 一覧も返す
- `--writable-only`: 書き込み可能な list のみ返す

返却:

```json
{
  "ok": true,
  "items": [
    {
      "id": "LIST_ID",
      "title": "Inbox",
      "isWritable": true,
      "source": {
        "id": "SOURCE_ID",
        "title": "iCloud",
        "type": "caldav"
      }
    }
  ],
  "sources": [
    {
      "id": "SOURCE_ID",
      "title": "iCloud",
      "type": "caldav",
      "isWritable": true
    }
  ],
  "count": 1
}
```

`--include-sources` を省略した場合、`sources` は返さない。

### `eventkit reminder-list get`

主な引数:

- `--id <id>`

返却:
`list` の items と同じ shape の 1 件を `{"ok": true, "item": {...}}` 形式で返す。

### `eventkit reminder-list create`

主な引数:

- `--input-json '<json>'` または `--input-file <path>` または `--input-stdin`

入力 JSON:

```json
{
  "title": "Groceries",
  "sourceId": "SOURCE_ID"
}
```

- `title`: 必須
- `sourceId`: 省略可。省略すると新規リマインダー用のデフォルト source を使う。明示する場合は `reminder-list list --include-sources` で `isWritable: true` の source id を選ぶ

返却:
成功時は作成された list を `{"ok": true, "item": {...}}` 形式で返す。

### `eventkit reminder-list delete`

主な引数:

- `--id <id>`

返却:

`{"ok": true, "deletedId": "...", "deletedItem": {...}}`。`deletedItem` は削除直前の list スナップショット（取得失敗時は省略されるが削除成功なら `ok: true`）。

## Calendar

### `eventkit calendar list`

主な引数:

- `--writable-only`

返却:

```json
{
  "ok": true,
  "items": [
    {
      "id": "CALENDAR_ID",
      "title": "Personal",
      "color": "#ff3b30",
      "isWritable": true,
      "source": {
        "id": "SOURCE_ID",
        "title": "iCloud",
        "type": "caldav"
      }
    }
  ],
  "count": 1
}
```

### `eventkit calendar get`

主な引数:

- `--id <id>`

返却:
`list` の items と同じ shape の 1 件を `{"ok": true, "item": {...}}` 形式で返す。

## Event

### `eventkit event list`

用途:
指定期間内のイベント一覧取得。全件取得はサポートしない。

主な引数:

- `--start <iso8601>`: 必須。相対日付トークン（`today` / `+3d` / `+2h` / `-30d` 等）も可
- `--end <iso8601>`: 必須（この時刻は含まない）。相対日付トークンも可
- `--calendar-id <id>`: 複数指定可。未知の ID（reminder list の ID を含む）があれば `NOT_FOUND`
- `--calendar-title <title>`: カレンダー名で絞る（大文字小文字無視の完全一致）。複数指定可。同名が複数あれば全部マッチ、0 件なら `NOT_FOUND` + candidates。`--calendar-id` と併用可（和集合）
- `--query <text>`: タイトル、メモ、場所を対象に大文字小文字区別なしの部分一致検索（OR）
- `--limit <n>`: デフォルト 10
- `--offset <n>`: デフォルト 0

ソート順: `start` 昇順。

`--start` / `--end` を必須にする理由は、AI が誤って巨大な期間を取得してトークンを消費するのを防ぐため。

`--start` / `--end` に相対トークンを使った場合、解決後の絶対時刻を示す `resolvedRange`（`{"start": ISO, "end": ISO}`）が応答に付く。相対トークンを使わなければ出ない。

返却:

```json
{
  "ok": true,
  "items": [
    {
      "id": "EVENT_ID_1",
      "occurrenceDate": "2026-04-08T10:00:00+09:00",
      "title": "Weekly Sync",
      "allDay": false,
      "isRecurring": true,
      "start": "2026-04-08T10:00:00+09:00",
      "end": "2026-04-08T10:30:00+09:00",
      "location": "Meeting Room A",
      "calendar": {
        "id": "CALENDAR_ID",
        "title": "Personal"
      }
    },
    {
      "id": "EVENT_ID_2",
      "occurrenceDate": "2026-04-08",
      "title": "Holiday",
      "allDay": true,
      "isRecurring": false,
      "start": "2026-04-08",
      "end": "2026-04-08",
      "calendar": {
        "id": "CALENDAR_ID",
        "title": "Personal"
      }
    }
  ],
  "count": 2,
  "hasMore": false
}
```

### `eventkit event get`

主な引数:

- `--id <id>`
- `--occurrence-date <iso8601>`: 繰り返しイベントの特定オカレンスを指定。繰り返しイベントでは必須

返却（時間指定・繰り返しイベント）:

```json
{
  "ok": true,
  "item": {
    "id": "EVENT_ID",
    "occurrenceDate": "2026-04-08T10:00:00+09:00",
    "title": "Weekly Sync",
    "allDay": false,
    "isRecurring": true,
    "start": "2026-04-08T10:00:00+09:00",
    "end": "2026-04-08T10:30:00+09:00",
    "location": "Meeting Room A",
    "notes": "Agenda in Notion",
    "url": "https://example.com",
    "calendar": {
      "id": "CALENDAR_ID",
      "title": "Personal"
    }
  }
}
```

返却（終日イベント）:

```json
{
  "ok": true,
  "item": {
    "id": "EVENT_ID",
    "occurrenceDate": "2026-04-08",
    "title": "Holiday",
    "allDay": true,
    "isRecurring": false,
    "start": "2026-04-08",
    "end": "2026-04-08",
    "calendar": {
      "id": "CALENDAR_ID",
      "title": "Personal"
    }
  }
}
```

- 終日イベントの例では `location` / `notes` / `url` が無いため、それらのキーは省略されている
- `allDay` は読み取り専用フィールド。入力では `start` / `end` の形式で判定する。
- `isRecurring` は読み取り専用フィールド。繰り返しイベントかどうかを示す。
- `occurrenceDate` は読み取り専用フィールド。そのオカレンスの開始日時。繰り返しイベントでは `id` + `occurrenceDate` の組でオカレンスを一意に特定する。非繰り返しイベントでは `start` と同値。
- `--occurrence-date` は非繰り返しイベントに渡しても受理される（無視される）。AI は `list` の出力から `id` + `occurrenceDate` を常にセットで渡すパターンに統一してよい。

### `eventkit event create`

主な引数:

- `--input-json '<json>'` または `--input-file <path>` または `--input-stdin`
- `--if-duplicate <warn|skip>`: 重複（同カレンダー・同 title・同 start/end）検出時の挙動。デフォルト `warn`。詳細はグローバル仕様「重複ガード」を参照。`event create` はバッチ（`items`）非対応
- `--dedupe-key <key>`: 重複の判定を出典キーで行う。詳細はグローバル仕様「出典キー」を参照

時間指定イベントの入力 JSON:

```json
{
  "title": "Weekly Sync",
  "calendarId": "CALENDAR_ID",
  "start": "2026-04-08T10:00:00+09:00",
  "end": "2026-04-08T10:30:00+09:00",
  "location": "Meeting Room A",
  "structuredLocation": {
    "title": "渋谷オフィス",
    "latitude": 35.6595,
    "longitude": 139.7005,
    "radius": 50
  },
  "notes": "Agenda in Notion",
  "url": "https://example.com",
  "alarms": [{"offsetMinutes": -15}]
}
```

- `calendarId` の代わりに `calendarTitle`（書き込み可能なカレンダー名・大文字小文字無視の完全一致）も使える。`calendarId` / `calendarTitle` は排他で、どちらか一方が必須（グローバル仕様「名前による対象指定」を参照）
- `location`: 文字列の場所名。Apple Calendar で自由テキスト表示される
- `structuredLocation`: 構造化された位置情報（省略可）。`title` + 緯度経度を指定すると Apple Calendar 上で地図表示される。`radius` は省略可
- `location` と `structuredLocation` は併用可能（両方指定したら両方保存される）。単純に場所名だけを入れたい場合は `location` のみで十分
- Zoom / Google Meet リンクは `url` もしくは `notes` 内の URL として保存する。EventKit の `url` フィールドは 1 本のみ
- `alarms`: 省略可。各要素は `offsetMinutes`（`start` 基準の分。負の値が「N 分前」）か `absoluteDate`（オフセット付き ISO 8601、または時刻の文脈の相対トークン）のどちらか一方だけを持つ。両方・どちらも無しは `INVALID_ARGUMENT`（`details.field: "alarms[N]"`）

終日イベントの入力 JSON:

```json
{
  "title": "Holiday",
  "calendarId": "CALENDAR_ID",
  "start": "2026-04-08",
  "end": "2026-04-08"
}
```

`start` / `end` の形式で終日かどうかを判定する:

- 日付のみ (`YYYY-MM-DD`) → 終日イベント
- datetime + offset (`YYYY-MM-DDTHH:MM:SS±HH:MM`) → 時間指定イベント
- 終日イベントの `end` は inclusive（単日イベントは `start` と `end` が同じ日付）
- `start` と `end` は同じ形式でなければならない（混在はエラー）
- 相対日付トークンも使える。`today` / `tomorrow` / `yesterday` / `+Nd` は date-only として解決されるため終日イベントに、`+Nh` / `-Nh` は時刻付き instant として解決されるため時間指定イベントになる。解決後の `start` / `end` が同形式でなければエラー

必須:

- `title`
- `calendarId` または `calendarTitle`（いずれか一方）
- `start`
- `end`

返却:

成功時は変更後の DetailDTO を `{"ok": true, "item": {...}}` 形式で返す。重複検出時は `warning` / `skipped` が付く（グローバル仕様「重複ガード」を参照）。

### `eventkit event update`

主な引数:

- `--id <id>`
- `--occurrence-date <iso8601>`: 繰り返しイベントの特定オカレンスを指定。繰り返しイベントでは必須
- `--input-json '<json>'` または `--input-file <path>` または `--input-stdin`

入力 JSON:

```json
{
  "title": "Weekly Sync (moved)",
  "start": "2026-04-08T11:00:00+09:00",
  "end": "2026-04-08T11:30:00+09:00",
  "location": null,
  "structuredLocation": {
    "title": "渋谷オフィス",
    "latitude": 35.6595,
    "longitude": 139.7005
  },
  "notes": "Updated agenda"
}
```

- `title`: `null` は `INVALID_ARGUMENT`（`details.field: "title"`）。タイトルはクリアできない
- `calendarId` の代わりに `calendarTitle`（書き込み可能なカレンダー名・大文字小文字無視の完全一致）でも移動先を指定できる。`calendarId` / `calendarTitle` は排他。どちらも `null` を渡すとエラー（移動先はクリアできない）
- `start` / `end`: 相対日付トークン（`today` / `tomorrow` / `yesterday` / `+Nd` / `+Nh`）も使える。`null` は `INVALID_ARGUMENT`
- `structuredLocation`: 未指定で既存保持、`null` で削除、値で置換。`radius` 省略可
- `alarms`: 未指定で既存保持、`[]` / `null` で全削除、値で時刻アラーム（相対・絶対）を全置換
- `--span <this|future>`: 繰り返しイベントの場合、デフォルト `this` は指定オカレンスのみ変更（`.thisEvent` span）。`future` を付けると以降のオカレンスも変更される。非繰り返しイベントに `future` を指定しても `this` として扱う（エラーにはならない）。`this` / `future` 以外は `INVALID_ARGUMENT`

返却:

成功時は変更後の DetailDTO を `{"ok": true, "item": {...}}` 形式で返す。

### `eventkit event delete`

主な引数:

- `--id <id>`
- `--occurrence-date <iso8601>`: 繰り返しイベントの特定オカレンスを指定。繰り返しイベントでは必須
- `--span <this|future>`: 繰り返しイベントの削除範囲。デフォルト `this`（指定オカレンスのみ、`.thisEvent` span）。`future` で以降のオカレンスも削除。非繰り返しイベントに `future` を指定しても `this` として扱う

返却:

`{"ok": true, "deletedId": "...", "deletedItem": {...}}`。`deletedItem` は削除直前の（オカレンス特定済みの）DetailDTO スナップショット（取得失敗時は省略されるが削除成功なら `ok: true`）。

### `eventkit event find-free-slots`

用途:
指定期間内で、既存イベントに塞がれていない空きスロットを算出する。

主な引数:

- `--start <iso8601>`: 必須。相対日付トークン（`today` / `+2h` 等）も可
- `--end <iso8601>`: 必須。相対日付トークンも可
- `--calendar-id <id>`: 対象カレンダーを絞る。複数指定可。未知の ID があれば `NOT_FOUND`
- `--calendar-title <title>`: カレンダー名で絞る（大文字小文字無視の完全一致）。複数指定可。0 件なら `NOT_FOUND` + candidates。`--calendar-id` と併用可（和集合）
- `--min-duration <minutes>`: 最小スロット長（分）。デフォルト 30。これ未満の隙間は除外

返却:

```json
{
  "ok": true,
  "items": [
    {
      "start": "2026-04-08T14:00:00+09:00",
      "end": "2026-04-08T15:30:00+09:00",
      "durationMinutes": 90
    }
  ],
  "count": 1
}
```

`--start` / `--end` に相対トークンを使った場合は `resolvedRange` が付く。

## Agenda

### `eventkit agenda`

用途:
対象日の「イベント + 期限到来リマインダー + 期限切れ（overdue）リマインダー」を 1 回の呼び出しでまとめて取得する。AI が「今日の予定」を最小往復で得るためのトップレベルコマンド。

主な引数:

- `--date <YYYY-MM-DD|today|tomorrow>`: 対象日。デフォルト `today`。`today` / `tomorrow` は大文字小文字を区別しない。それ以外（`yesterday` や `+1d` 等）は `INVALID_ARGUMENT`
- `--calendar-id <id>`: イベントを絞るカレンダー ID。複数指定可。未知の ID があれば `NOT_FOUND`
- `--list-id <id>`: リマインダーを絞るリスト ID。複数指定可。未知の ID があれば `NOT_FOUND`
- `--no-overdue`: overdue リマインダーを出力から除外する

対象範囲:

- イベント: 対象日のローカル 00:00〜翌 00:00（半開区間）に掛かるもの
- `dueReminders`: `dueDate` がその範囲に入る open リマインダー
- `overdueReminders`: `dueDate` が範囲開始より前の open リマインダー（期限切れ）

返却:

```json
{
  "ok": true,
  "date": "2026-04-08",
  "range": {
    "start": "2026-04-08T00:00:00+09:00",
    "end": "2026-04-09T00:00:00+09:00"
  },
  "events": [],
  "eventCount": 0,
  "dueReminders": [],
  "dueReminderCount": 0,
  "overdueReminders": [],
  "overdueReminderCount": 0
}
```

- `events` は `event list`、`dueReminders` / `overdueReminders` は `reminder list` と同じ SummaryDTO 形式
- 各配列は 50 件上限で打ち切られるが、対応する `*Count` は打ち切り前の総数を返す
- `--no-overdue` を付けると `overdueReminders` / `overdueReminderCount` の両キーが省略される

## Auth

### `eventkit auth status`

カレンダーとリマインダーの権限の状態を返す。権限は要求せず、ダイアログも出さない。未許可でも `ok: true`、終了コード 0 で返る。

```json
{"ok": true, "item": {"calendars": "fullAccess", "reminders": "notDetermined"}}
```

| 値 | 意味 |
|----|------|
| `fullAccess` | 許可済み |
| `notDetermined` | まだ許可も拒否もしていない。サンドボックス内では、許可済みでもこの値になることがある |
| `denied` | 拒否されている |
| `restricted` | ポリシーで制限されている |
| `writeOnly` | カレンダーが「イベントの追加のみ」許可 |
| `unknown` | 上記以外の状態 |

## 実装状況と対象外

実装済み:

- reminder の基本 CRUD + uncomplete
- reminder-list の list / get / create / delete
- calendar の list / get
- event の list / get / create / update / delete
- reminder の tags（`notes` 内 `#xxx` 形式、list フィルタ対応）
- reminder の geofence（位置ベースリマインダー、`location` フィールド）
- event の structured location 書き込み
- event の `--span this|future` フラグ（update / delete）
- event の alarms 書き込み（相対オフセット / 絶対時刻）
- reminder の alarms 書き込み（`dueDate` 基準の相対オフセット / 絶対時刻）
- free slot 検索（`event find-free-slots`）
- `agenda` コマンド（対象日のイベント + due / overdue リマインダーをまとめて取得）

AI 使いやすさ改善 batch（実装済み）:

- エラーの自己回復化: 主要なエラーに `hint` を付与（全エラーではない。グローバル仕様「出力 envelope」を参照）。`details` に `field` / `option` / `candidateIds` / `candidateTitles` / `missingIds` / `itemIndex` / `createdIds` / `status` を状況別に同梱。JSON デコードエラーの具体化
- 引数エラーの JSON 化（parse エラーも `INVALID_ARGUMENT` envelope で返す）
- 権限エラーの原因分類（`details.status`、サンドボックスによる XPC 遮断の検出）
- 相対日付トークン（`today` / `tomorrow` / `yesterday` / `+Nd` / `-Nd` / `+Nh` / `-Nh`）と、相対トークン使用時の `resolvedRange`
- 名前による対象指定: create / update の `listTitle` / `calendarTitle`、list フィルタの `--list-title` / `--calendar-title`
- 削除応答の `deletedItem`（reminder / event / reminder-list の delete）
- 複数 ID の `reminder complete` / `uncomplete`（アトミック解決・重複除去・件数による応答形式）
- `reminder create` のバッチ作成（`items`、1〜50 件、検証先行）
- 重複ガード `--if-duplicate <warn|skip>`（`reminder create` / `event create`）と出典キー `--dedupe-key`

実装しない（対象外）:

- reminder の recurrence（繰り返しルール）— 利用頻度が低いため未対応。`reminder get` 出力の `recurrenceRules` フィールドは読み取り専用
- event の recurrence 書き込み — UI 面の設計コストが高いため未対応。`event get` 出力の `recurrenceRules` フィールドは読み取り専用
- reminder のサブタスク — EventKit 公開 API で未サポート
- イベントの attendees 管理 — EventKit 公開 API で未サポート

後続追加でも既存の resource 階層と JSON 契約は変えない。
拡張機能は、新しいフィールドを JSON 入力に追加しても既存コマンド名は変えない。

## 付録

### Priority マッピング

CLI の priority 値と EventKit 内部値の対応:

| CLI 値 | EventKit 内部値 | 備考 |
|--------|-----------------|------|
| `none` | 0 | 優先度なし |
| `low` | 9 | Apple Reminders の「低」 |
| `medium` | 5 | Apple Reminders の「中」 |
| `high` | 1 | Apple Reminders の「高」 |
