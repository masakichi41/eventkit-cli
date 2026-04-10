# Decision 0001: AI First な CLI 契約

## 背景

このプロジェクトは人間がターミナルで対話的に使うことより、AI エージェントが安定して呼び出すことを主目的にしている。
そのため、人間向けの短い入力や整形出力よりも、曖昧さのない入出力契約を優先する必要がある。

## 決定

- CLI は JSON-only とし、プレーンテキスト出力を実装しない
- トップレベル資源は `reminder` / `reminder-list` / `calendar` / `event` に限定する
- 変更系コマンドはすべて ID 指定前提にする
- `create` / `update` は JSON-only とし、`--input-json` / `--input-file` / `--input-stdin` のいずれか一つを必須にする
- `list` は検索機能を統合し、`find` を別コマンドに分けない
- `reminder-list create` に必要な source discovery は `reminder-list list --include-sources` に統合する
- `reminder list` の `status` デフォルトは `open` にする
- `event list` は `--start` / `--end` を必須にする
- free slot 検索は v1 から外す

## 理由

- JSON-only にすると出力モード分岐が消え、実装とテストの両方が軽くなる
- ID 指定前提にすると AI による誤更新を避けやすい
- JSON-only input にすると `未指定` と `null` を区別でき、update 契約が壊れない
- `list` に検索を統合すると AI の道筋が `list -> id解決 -> mutate` に固定される（イベントでは `id` + `occurrenceDate` の組で対象を特定する）
- source 専用のトップレベルコマンドを避けることで、CLI の公開面積を抑えられる
- `status=open` をデフォルトにすると、AI が通常の未完了タスク探索で不要な結果を受け取らずに済む
- 期間必須にすると `event list` が巨大出力になりにくい

## 影響

- 人間向けの短縮入力や見やすいテキスト出力は意図的に捨てる
- Skill 側は JSON を前提にした呼び出し例だけを持てばよい
- 将来機能追加するときも、基本的には既存 `create` / `update` JSON shape を広げればよい
