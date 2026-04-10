# Decision 0003: 繰り返しイベント・日時表現の v1 方針

## 背景

MVP では recurrence（繰り返しルール）の作成・設定を後回しにしているが、実ユーザーのカレンダーには既存の繰り返し予定が存在する。`event update` / `event delete` を繰り返しイベントに対して実行したときの挙動を定義しておかないと、AI が誤って全オカレンスを変更・削除するリスクがある。

また、日時表現についてタイムゾーン意図の保存とリマインダーの日付のみ期限に関する設計を固定する。

## 決定

### 繰り返しイベントの update / delete

- v1 では繰り返しイベントの `update` / `delete` は常に**単一オカレンスのみ**を対象とする（EventKit の `.thisEvent` span）
- `event get` / `event list` の返却に `isRecurring` と `occurrenceDate` フィールド（読み取り専用）を追加する
- 繰り返しイベントの `get` / `update` / `delete` では `--occurrence-date` フラグを必須とする
- `event list` の各オカレンスは `id` + `occurrenceDate` の組で一意に特定される
- 「以降すべて変更」は post-MVP で `--span this|future` フラグとして追加する

理由: `calendarItemIdentifier` は繰り返しシリーズ全体で共通のため、`id` だけではオカレンスを区別できない。`occurrenceDate` を併用することで、AI が `list` で取得したオカレンスを正確に指定できる。単一オカレンス限定にすれば、影響範囲が最小限に収まる。

### タイムゾーン表現

- v1 ではオフセット付き ISO 8601 を**絶対時刻**として扱う
- `get` の出力をそのまま `update` の入力に使っても時刻は変わらない（同一の絶対時刻を表すため）
- DTO に `timeZone`（IANA 名）フィールドは含めない
- `timeZone` は recurrence サポート時に追加する（繰り返しイベントでは DST 切り替え時にオフセットだけでは不十分なため）

理由: 非繰り返しイベントは特定の瞬間に発生するため、絶対時刻（offset）で十分。元の wall-clock 時刻の意図を保存する必要が出るのは recurrence のみ。

### リマインダーの日付のみ期限

- `dueDate` にも `YYYY-MM-DD` 形式を許可する
- 日付のみの場合は時刻なし期限として扱う（EventKit の `dueDateComponents` に年月日のみセット）
- 出力でも時刻なし期限は `YYYY-MM-DD` で返す

理由: Apple Reminders では「日付だけの期限」が一般的。これを midnight に潰すと通知挙動やソート順が変わる。イベントの終日パターンと同じ形式を使うことで一貫性を保つ。

フィルタ比較規則: `--due-start` / `--due-end` との比較では、日付のみ `dueDate` は当日の `00:00:00`（システムローカルタイムゾーン）として扱う。

## 影響

- `EventDetailDTO` / `EventSummaryDTO` に `isRecurring` と `occurrenceDate` フィールドが追加される
- `event update` / `event delete` は常に `.thisEvent` で save する実装になる
- `dueDate` のパース処理で日付のみ（`YYYY-MM-DD`）と日時（`YYYY-MM-DDTHH:MM:SS±HH:MM`）の両方を受け付ける必要がある
- recurrence サポート追加時に `--span` フラグと `timeZone` フィールドが拡張される
