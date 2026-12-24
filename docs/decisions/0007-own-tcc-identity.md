# 0007: eventkit 自身に TCC 権限を持たせる

## 背景

macOS は CLI の TCC 権限を、起動元アプリ（responsible process）に帰属させる。Developer ID で署名していても変わらない。そのため、ターミナルやエージェントごとにカレンダーとリマインダーの許可が必要だった。

## 決定

1. 起動直後に、`responsibility_spawnattrs_setdisclaim` と `POSIX_SPAWN_SETEXEC` を指定した `posix_spawn` で自分を 1 回だけ起動し直し、eventkit 自身を responsible process にする（`ResponsibleProcess`）
2. バイナリを `eventkit.app` に入れて配布し、`eventkit` コマンドはその実行ファイルへの symlink にする（`scripts/make-app.sh`）

`.app` に入れるのは、TCC が単体の実行ファイルをパスで、`.app` を bundle ID で識別するため。Homebrew はバージョンごとに Cellar のパスが変わるので、単体のままでは `brew upgrade` のたびに許可が外れる。どちらも macOS 27.3 の `tccd` のログで確認した。

## 影響

- 許可は 1 回で済む。一方、`eventkit` を実行できるすべてのプロセスがその権限を使える
- 既存ユーザーは更新後に一度だけ許可し直す
- `responsibility_spawnattrs_setdisclaim` は非公開 API なので、実行時に探す。見つからない場合や起動に失敗した場合は、従来どおり起動元アプリの権限で動く

## 採用しなかった案

- 常駐ヘルパーと XPC 通信: 公開 API だけで実現できるが、この CLI には構成が大きすぎる
