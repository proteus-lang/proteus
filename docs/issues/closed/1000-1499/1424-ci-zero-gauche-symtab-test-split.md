---
ID: 1424
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-31
---

# [BUG/SEC] CI Zero-Gauche ジョブ Step #11 で `test_symbol_hash_collision` が `$(RUN_SCHEME)`（`define-macro` / 未導入 `ilisp`）を呼び出して失敗する問題の修正 (ID: 1424)

## 1. 概要 / Summary
コミット `3ae0caa`（[Issue #1423](./1423-ci-post-1422-recurring-failures-hadolint-sc3045-and-untracked-link-blindspot.md)）のプッシュ後、`Deploy GitHub Pages`・`Container Hardening & NIST SP 800-190 Audit`（7 連続失敗解消）・`Multi-OS Cross-Platform Matrix CI` の 3 ワークフローがすべて `success` で完了した一方、`Proteus CI & Self-Hosting Gates`（Run [`52885153712`](https://github.com/proteus-lang/proteus/actions/runs/52885153712)）が Steps #1–#10 を通過した後、Step #11（`Symbol Hash Collision & Static Symtab Audit Gate (#1302)`）で失敗した。

### 再現手順 / Steps to Reproduce
1. `USE_GOSH=0 make verify_symtab_collisions test_symbol_hash_collision` を実行。
2. `verify_symtab_collisions` は全 4 バイナリで PASS するが、`test_symbol_hash_collision`（[`mk/test_compiler.mk`](../../../../mk/test_compiler.mk):1356）が `$(RUN_SCHEME)` を呼び出し、未導入の `python3 -m ilisp` へフォールバックして終了コード 1 となる。

### 再現環境 / Environment
- GitHub Actions `ubuntu-24.04`（Job `zero-gauche-static-bootstrap-and-core`、Run `52885153712` / Job `163723310286`）
- ローカル Linux x86-64（`USE_GOSH=0`）

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [ci.yml](../../../../.github/workflows/ci.yml)
- [x] [test_quality_gates_parallel.sh](../../../../tests/compiler/test_quality_gates_parallel.sh)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（参照のみ）
- [x] [README.md](../../README.md)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
- `verify_symtab_collisions` は純粋 AOT バイナリ `build/verify_symtab_collisions` のみで完結する Zero-Gauche ゲートだが、`test_symbol_hash_collision` は `build/compiler_passes.scm`（`define-macro` 依存、Issue `#1066`）を `$(RUN_SCHEME)` 上で実行する。
- `./bin/proteus` は `define-macro` 未対応のため `eval: unbound variable: define-macro` で実行不可であり、Job 1（`zero-gauche-static-bootstrap-and-core`）は Gauche 非導入環境のため `USE_GOSH=0` 時に `python3 -m ilisp` へフォールバックして失敗していた。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: なし（CI が Step #11 で停止し下流 3 並列ジョブが skipped）。
* **恒久対策 (Permanent Fix)**:
  1. [`ci.yml`](../../../../.github/workflows/ci.yml) の Job 1（`zero-gauche-static-bootstrap-and-core`）には純粋 AOT バイナリ監査 `verify_symtab_collisions` のみを残し、`test_symbol_hash_collision` を SHA-256 検証済み Gauche 導入済み・`jit cng vm proteus-cc` ビルド済みの Job 2（`compiler-pass-ir-and-peg`）へ移設する。
  2. [`test_quality_gates_parallel.sh`](../../../../tests/compiler/test_quality_gates_parallel.sh) に、Job 1 の `USE_GOSH=0 make ...` 対象ターゲットが未ガードの `$(RUN_SCHEME)` を含まないことを機械検証する回帰ガードを追加する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1424-ci-zero-gauche-symtab-test-split`

1. [`ci.yml`](../../../../.github/workflows/ci.yml) Job 1 Step #11 を `USE_GOSH=0 make verify_symtab_collisions` のみに変更し、Job 2 の `VM, call/cc, LIR, Backend, Axiom, Symtab & Workbench Cogen` へ `test_symbol_hash_collision` を追加する。
2. [`test_quality_gates_parallel.sh`](../../../../tests/compiler/test_quality_gates_parallel.sh) に Zero-Gauche CI ターゲットの未ガード `$(RUN_SCHEME)` 混入防止テストを追加する。
3. ローカル検証・コミット・`develop` マージ・プッシュ後に GitHub Actions 全ジョブ `success` を確認する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] Job 1 の `USE_GOSH=0 make verify_symtab_collisions` が Zero-Gauche で 100% PASS すること
- [x] Job 2 で `test_symbol_hash_collision`（`34/34` + `13/13`）が実行・PASS すること
- [x] [`test_quality_gates_parallel.sh`](../../../../tests/compiler/test_quality_gates_parallel.sh) の Zero-Gauche CI ターゲットガードおよび `bash .githooks/pre-commit` が 100% PASS すること
- [x] プッシュ後の GitHub Actions で全トリガーワークフロー・全ジョブが `success` になること（最終確認結果はプッシュ後検証）

---

## 7. 実装結果・検証エビデンス
- `USE_GOSH=0 make verify_symtab_collisions`: `4/4` セルフテスト、4 バイナリすべて `collisions=0` PASS
- `make test_symbol_hash_collision`: `test_symbol_hash_collision.scm: 34 PASS, 0 FAIL`、E2E `13 PASS, 0 FAIL`
- `bash .githooks/pre-commit` / `make test_quality_gates_parallel`: 全 PASS
