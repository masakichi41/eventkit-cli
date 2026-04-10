# Decision 0002: AI Skill 観点からの設計改善

## 背景

CLI を AI の Skill として運用する観点からレビューし、いくつかの設計改善を決定した。

## 決定

### JSON 入力: `--input-stdin` フラグの追加

- `--input-json` / `--input-file` に加え、`--input-stdin` を追加する
- 3 つのうちいずれか 1 つを必須とする。未指定の場合は `INVALID_ARGUMENT`
- 暗黙の stdin fallback は行わない（ハング防止）

理由: AI がシェル経由で `--input-json` を渡す際、JSON 中の引用符や特殊文字のエスケープが壊れやすい。`--input-stdin` を明示フラグにすることでパイプ経由のエスケープ回避と、未指定時のハング防止を両立する。

### ~~create 時の listId / calendarId をオプション化~~ → 撤回

当初は省略可能にする方針だったが、AI 自動実行では「成功したが意図しないリスト/カレンダーに入った」が最も避けるべき事態であるため、`listId` / `calendarId` は必須に戻す。`list -> id解決 -> create` の推奨ワークフローと整合する。

### create / update / complete の戻り値

- `create` / `update` / `complete` は変更後の DetailDTO を `{"ok": true, "item": {...}}` 形式で返す

理由: AI が変更結果の確認に追加の `get` を呼ぶ必要がなくなる。

### タイムゾーン

- 入力: ISO 8601 でオフセット付き必須（例: `+09:00`）。オフセットなしは `INVALID_ARGUMENT`
- 出力: システムのローカルタイムゾーンにオフセット付きで返す

### ページネーション

- `list` コマンドに `--offset` を追加する
- `--limit` のデフォルトは 10

### 終日イベント

- `allDay` ブール値を入力から削除する
- `start` / `end` の形式で終日かどうかを判定する:
  - 日付のみ (`YYYY-MM-DD`) → 終日イベント
  - datetime + offset (`YYYY-MM-DDTHH:MM:SS±HH:MM`) → 時間指定イベント
- 終日イベントの `end` は inclusive（単日イベントは `start` と `end` が同じ日付）
- 出力には `allDay` を読み取り専用フィールドとして含める

### 検索とフィルタ

- `--query` は大文字小文字区別なしの部分一致。タイトル、メモ、URL を OR で検索
- `--due-start` / `--due-end` 指定時、due なしのリマインダーはフィルタ結果に含めない
- バッチ操作は導入しない。変更系は常に単一 ID
- `--limit` のデフォルトは 10

## 影響

- JSON 入力の手段が 3 つに増えるが、排他制約と必須制約で曖昧さは残らない
- `listId` / `calendarId` は必須のままなので、AI は `list` で事前に ID を解決する必要がある
- 終日イベントの入力パースが format-based detection になる
