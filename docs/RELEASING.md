# Releasing

`v*` タグを push すると `.github/workflows/release.yml` が起動し、universal binary のビルド → Developer ID 署名（hardened runtime）→ notarization → GitHub Release 作成 → `masakichi41/homebrew-tap` の Formula 更新までを自動で行う。

成果物の zip には実行バイナリ `eventkit` に加えて、Skill 同梱用のリソースバンドル `eventkit-cli_EventKitCLI.bundle` が含まれる。Formula は両方を `libexec` に置き、`bin` には symlink を張る（`Bundle.module` が実行バイナリの実体パス基準で bundle を解決するため）。

## 前提

- リポジトリが public であること（Homebrew が Release アセットを認証無しでダウンロードするため）
- 以下の repository secrets が設定済みであること（kbled と同一のもので良い）

| Secret | 説明 |
| --- | --- |
| `DEVELOPER_ID_CERT_P12` | "Developer ID Application" 証明書を .p12 でエクスポートし base64 したもの（`base64 -i cert.p12 \| pbcopy`） |
| `DEVELOPER_ID_CERT_PASSWORD` | .p12 のパスワード |
| `NOTARY_KEY_ID` | App Store Connect API キー ID |
| `NOTARY_ISSUER_ID` | App Store Connect API issuer ID |
| `NOTARY_KEY_P8` | App Store Connect API の .p8 キーファイルの中身 |
| `TAP_TOKEN` | `masakichi41/homebrew-tap` に push できる GitHub token（fine-grained PAT、Contents: Read and write） |

## 手順

1. `Sources/eventkit/Root.swift` の `Root.version` をタグと同じ値に上げる（不一致だと workflow が fail する）
2. コミットして、タグを push:

```sh
git tag v0.1.0
git push origin main v0.1.0
```

3. workflow 完了後の確認:

```sh
brew install masakichi41/tap/eventkit-cli
eventkit --version
```

## 署名に関するメモ

- hardened runtime（`--options runtime`）で署名するが、EventKit / TCC アクセスに entitlements は不要（実機検証済み。remindctl も同方式）
- TCC の用途説明キーはバイナリの `__TEXT __info_plist` セクションに埋め込み済みなので、Info.plist の同梱は不要
