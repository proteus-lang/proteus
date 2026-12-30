---
ID: 1415
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Linux x86-64 CI および pre-commit ゲートからの Gauche (gosh) 導入・フォールバック依存の完全撤廃 (ID: 1415)

## 1. 概要 / Summary
通常の開発環境では `bin/proteus-boot` / `bin/proteus` により Zero-Gauche で動作している一方、`.github/workflows/ci.yml` では初回 `pre-commit` ゲートが `./bootstrap.sh`（`bin/proteus` 生成）より先に実行されるため、外部から `gosh`（Gauche）をインストールして `RUN_PROTEUS_SCRIPT` フォールバックに依存している。この構成差が [Issue #1411](./closed/1000-1499/1411-ci-test-verify-module-headers-gosh-string-to-utf8-unbound.md) のような CI 専用失敗の遠因となっている。

本 Issue では、`bin/proteus-boot` または軽量 AOT テストランナーを活用して Linux x86-64 CI の `pre-commit`・静的ゲートから `gosh` 導入とフォールバック依存を完全撤廃し、ローカルと CI の実行環境を一致させる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1411](./closed/1000-1499/1411-ci-test-verify-module-headers-gosh-string-to-utf8-unbound.md)（`gosh` フォールバックでの `string->utf8` 未定義障害）
  - [.github/workflows/ci.yml](../../.github/workflows/ci.yml)
  - [.githooks/pre-commit](../../.githooks/pre-commit)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [.github/workflows/ci.yml](../../.github/workflows/ci.yml) — Gauche インストール手順およびゲート実行順序の見直し
- [ ] [.githooks/pre-commit](../../.githooks/pre-commit)
- [ ] [Makefile](../../Makefile) — `RUN_PROTEUS_SCRIPT` / `USE_GOSH` の解決規則
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [mk/test_runtime.mk](../../mk/test_runtime.mk)
- [ ] [mk/bench.mk](../../mk/bench.mk)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1415-eliminate-gauche-gosh-dependency-from-ci-and-precommit`

1. （`/polish-issue` にて `bin/proteus-boot` 単体で実行可能なステップ・AOT 化すべき検証ランナー・`./bootstrap.sh` との実行順序・`os_matrix.yml` への影響有無を精査する。）
2. Linux x86-64 CI の `Static, R7RS Traceability, Regression & Pre-Commit Gates` ステップが `gosh` なしで完結するよう、`bin/proteus-boot`（または AOT バイナリ）優先経路を確立する。
3. `.github/workflows/ci.yml` から Gauche バイナリの `curl` ダウンロード＆展開を削除し、`gosh` 未インストール環境で全 CI ゲートが再現することを確認する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `USE_GOSH=0` かつ `gosh` 未インストール相当環境で、CI の `Static, R7RS Traceability, Regression & Pre-Commit Gates` ステップおよび `./bootstrap.sh` が 100% PASS すること
- [ ] `.github/workflows/ci.yml` の Linux x86-64 ジョブから Gauche 導入手順が撤廃されていること
- [ ] `bash .githooks/pre-commit`、`make verify_zero_gauche`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）がすべて PASS すること
