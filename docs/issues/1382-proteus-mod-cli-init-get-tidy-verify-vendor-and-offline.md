---
ID: 1382
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] 統合ドライバ proteus mod CLI サブコマンド群（init / get / tidy / verify / vendor / graph / why ＆ PROTEUS_OFFLINE=1 エアギャップ完全再現） (ID: 1382)

## 1. 概要 / Summary
独立バイナリを増やさず統合ドライバ `proteus`（[driver.scm](../../src/driver/driver.scm), [cli_common.scm](../../src/driver/cli_common.scm)）のサブコマンドとして、Go Modules と同等の直感的な操作体系を持つ **`proteus mod`** を実装する。

- `proteus mod init <module-path>`: 最小の `proteus.mod`（現行カーネル ABI 自動設定）を生成。
- `proteus mod get <url-or-mod>@<version>`: 対象モジュールを取得・展開・SHA-256 / ツリーハッシュ計算し、`proteus.mod` と `proteus.sum` を原子的更新。
- `proteus mod tidy`: プロジェクト内の全 `.scm` / `.sld` を R7RS 構文解析（正規表現ではなく [010_library.scm](../../src/frontends/scheme/010_library.scm) ベース、`cond-expand` 考慮）して `(import ...)` を走査し、不足依存の追加と未使用依存の削除を自動実行。
- `proteus mod verify`: `proteus.sum`・キャッシュ内 `.sld` のツリーハッシュ・要求 `proteus-abi` 互換性を全件検証（1 箇所でも乖離すれば非 0 終了）。
- `proteus mod vendor` ＆ `PROTEUS_OFFLINE=1`: 企業内エアギャップ環境・完全再現 CI 向けに全推移的依存をプロジェクトローカル `vendor/` へ展開し、ネットワーク遮断下で 100% オフラインビルド可能にする。
- `proteus mod graph` / `proteus mod why <lib>`: 依存グラフと参照元を人間向け・S 式（AI エージェント向け）の双方で可視化。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [driver.scm](../../src/driver/driver.scm)
  - [cli_common.scm](../../src/driver/cli_common.scm)
  - [010_library.scm](../../src/frontends/scheme/010_library.scm)
- 前提 Issue:
  - [Issue #1379 (proteus.mod / proteus.sum スキーマ・MVS・統一 .sld 解決規約)](./1379-proteus-mod-manifest-sum-mvs-and-unified-sld-resolver.md)
  - [Issue #1380 ((proteus net uri) ＆ (proteus net http client))](./1380-proteus-net-uri-and-http-client-with-tls-and-ssrf-guard.md)
  - [Issue #1381 (純粋 Scheme .tar.gz 展開器 ＆ コンテンツアドレス・モジュールキャッシュ)](./1381-mod-safe-pure-scheme-targz-extractor-and-content-addressed-cache.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/driver/mod_cli.scm`（新規：`proteus mod` サブコマンド実装）
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [cli_common.scm](../../src/driver/cli_common.scm)
- [ ] [010_library.scm](../../src/frontends/scheme/010_library.scm)
- [ ] `tests/compiler/test_proteus_mod_cli_e2e.sh`（新規：ローカル HTTP サーバ対向＋オフライン／vendor E2E テスト）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1382-proteus-mod-cli-subcommands`

> （`polish-issue` フェーズで詳細化予定）

1. `proteus mod` ディスパッチャを [cli_common.scm](../../src/driver/cli_common.scm) / [driver.scm](../../src/driver/driver.scm) へ統合し、全サブコマンド（`init` / `get` / `tidy` / `verify` / `vendor` / `graph` / `why`）のヘルプ・終了コード・`--diag-format=sexpr` 出力を統一する。
2. `PROTEUS_OFFLINE=1`（または `--offline`）時は一切のネットワークソケット作成を行わず、ローカルキャッシュまたは `vendor/` のみで解決・検証が完結するよう強制する。
3. テスト内に外部インターネット不要のローカル Proteus HTTP アーカイブサーバを立て、`init → get → tidy → verify → vendor → PROTEUS_OFFLINE=1 build & run` の全ライフサイクルを自動 E2E 検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `proteus mod init / get / tidy / verify / vendor / graph / why` が外部 `git`/`curl`/`tar` ゼロ依存で E2E 完走すること
- [ ] `PROTEUS_OFFLINE=1` 下でネットワークアクセス一切なしに `vendor/` およびローカルキャッシュから AOT / VM / JIT ビルド・実行が再現できること
- [ ] キャッシュ内 `.sld` の 1 バイト改ざんや `proteus.sum` 不一致を `proteus mod verify` が即座に Fail-Closed 検出すること
- [ ] `make verify_zero_gauche`、`make lint_sexpr`、`make check_scheme_no_diff`、`./bootstrap.sh` がすべて PASS すること
