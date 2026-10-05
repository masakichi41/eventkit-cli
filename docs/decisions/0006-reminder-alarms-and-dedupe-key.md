# Decision 0006: リマインダーの時刻アラームと出典キーによる重複判定

## 背景

OpenClaw から大学ポータルの課題やメールの締切を Apple Reminders に登録する用途で、次の 2 つが必要になった。

- 締切の 24 時間前・3 時間前、前日 21:00 などに通知を出す
- 同じ課題を何度取り込んでも二重に登録しない。タイトルの表記ゆれや締切の変更があっても同じものと判定する

リマインダーの時刻アラームは当初「EventKit 側の挙動が不安定」として対象外にしていたが、具体的な再現条件は記録されていなかった。重複ガード（`--if-duplicate`）は title + 期限で判定するため、締切が変わると別物になる。

## 決定

### リマインダーの `alarms`

- `reminder create` / `update` に `alarms` を追加する。形は event と共通で、各要素は `{"offsetMinutes": N}` か `{"absoluteDate": "<ISO 8601>"}` のどちらか一方
- event の `alarms` も `absoluteDate` を受け付けるようにし、出力にも絶対時刻のアラームを含める（従来は相対だけを出していた）
- `offsetMinutes` は `EKAlarm(relativeOffset:)` としてそのまま保存する。時刻付きの `dueDate` が無い場合（date-only・期限なし）は `INVALID_ARGUMENT` にして、`hint` で時刻付きの期限か `absoluteDate` を案内する
- update では `alarms` か `dueDate` を指定したときだけこの検査をする。Reminders アプリ側で付いたアラームが原因で、無関係な update が失敗しないようにするため

### `--dedupe-key`

- `reminder create` / `event create` に `--dedupe-key <key>` を追加する。指定すると、重複の判定を「`notes` にキーをトークンとして持つか」に切り替える
- キーは作成するアイテムの `notes` に自動で追記する。呼び出し側がキーを `notes` に入れ忘れて判定が効かなくなる事故を防ぐため
- 判定範囲は reminder がすべてのリストの open なもの、event がすべてのカレンダーの前後 1 年。出典キーは全体で一意なので、追加先リストの推定が実行ごとに揺れても重複を拾えるようにする
- 専用フィールドではなく CLI オプションにする。EventKit に任意のメタデータ欄が無く、保存先は結局 `notes` になるため、JSON 契約を増やさずに済む

## 検証

macOS 27 の実機で、remindd の unified log（`com.apple.reminderkit:alarmEngine`）を見て確かめた。

- `dueDate` 16:49、`offsetMinutes: -30` のリマインダーを作ると、remindd は time alarm として `fireDate` 16:19 で次のアラームをスケジュールした
- `dueDate` を 17:10 に変えると、同じアラームの `fireDate` が 16:40 に変わった（相対アラームは期限に追従する）
- date-only の期限 + `absoluteDate` のアラームも、指定時刻でスケジュールされた
- Reminders アプリで期限時刻を付けた既存のリマインダーは、期限ちょうどの通知を `absoluteDate` のアラームとして持っていた

通知が実際に表示されるところまでは見ていない（スケジュール済みの時点でテスト用リストを削除した）。

## 影響

- `reminder get` / `event get` の `alarms` に `absoluteDate` の要素が出るようになる。Reminders アプリで期限時刻を付けたリマインダーは、期限ちょうどの通知がここに出る
- update の `alarms` は時刻のアラームを全置換するので、上の期限通知も置き換わる
