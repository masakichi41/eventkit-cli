# Releasing

`v*` タグを push すると `.github/workflows/release.yml` が起動し、universal binary のビルド → Developer ID 署名（hardened runtime）→ notarization → GitHub Release 作成 → `masakichi41/homebrew-tap` の Formula 更新までを自動で行う。

成果物の zip に入るのは実行バイナリ `eventkit`、`LICENSE`、`README.md` だけ。Formula は `eventkit` を `bin` に直接 install する。

以前は `install-skill` 用のリソースバンドル `eventkit-cli_EventKitCLI.bundle` も同梱し、`Bundle.module` が実体パス基準で解決できるよう `libexec` に置いて `bin` から symlink していた。`install-skill` の廃止（[ADR 0005](decisions/0005-skill-distribution-via-repository.md)）でリソースバンドルが無くなったため、この構成は不要になった。TCC の用途説明キーはバイナリの `__TEXT __info_plist` セクションに埋め込まれているので、バイナリの置き場所は権限に影響しない。

Agent Skill はバイナリに同梱せず、リポジトリの `skills/eventkit-cli/` から配布する（Claude Code の plugin marketplace、`npx skills add`、OpenClaw）。Skill の更新はリリース作業と独立していて、`main` に push した時点で配布元が更新される（利用者の手元に届くタイミングは各ツールの更新操作による。README 参照）。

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

- hardened runtime（`--options runtime`）で署名するが、EventKit / TCC アクセスに entitlements は不要（実機検証済み。remindctl も同方式）。ただし検証したのは Terminal などのターミナルアプリから起動し、そのアプリが TCC の responsible process になる場合に限る。launchd 配下のデーモンや、eventkit 自身が responsible process になる起動経路では未検証
- TCC の用途説明キーはバイナリの `__TEXT __info_plist` セクションに埋め込み済みなので、Info.plist の同梱は不要
