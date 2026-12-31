---
ID: 1426
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-31
---

# [BUG/SEC] `#1420`（`%str-ref` `+11` 統一・Scheme バックエンド更新）後のテスト期待値 ＆ `contrib/*.sld` ドリフト同期（CI Job 3 Step #8 / Job 4 Step #7 失敗解消） (ID: 1426)

## 1. 概要 / Summary
コミット `a18be8a`（[Issue #1425](./1425-playground-r7rs-wasm-numbers-strict-pass.md)）のプッシュ後、`Multi-OS Cross-Platform Matrix CI` および `Proteus CI & Self-Hosting Gates`（Run [`52891088245`](https://github.com/proteus-lang/proteus/actions/runs/52891088245)）の **Job 1（`zero-gauche-static-bootstrap-and-core`）が `success`** となり、下流 3 並列ジョブが起動した結果、Job 3 Step #8 および Job 4 Step #7 で [`#1420`](./1420-playground-scheme-backend-stdlib-calls-vm-execution-error.md) による 3 件の期待値・生成物ドリフトが検出された。

### 再現手順 / Steps to Reproduce
1. `make test_scheme_backend_s1 test_polyglot_dispatch test_c_derived_sld_factory` を実行。
2. `test_scheme_backend_s1`: `emitted S1 includes unified Polyglot string layout (+8 C99, +3 Scheme)` が FAIL。
3. `test_polyglot_dispatch`: `6.2 Scheme backend emits unified string (+ s_... 3) and data d_g_pgd_val` が FAIL。
4. `test_c_derived_sld_factory`: `ERROR: Drift detected for sha256!`（`51/52`）。

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [test_scheme_backend_s1.scm](../../../../tests/backend/test_scheme_backend_s1.scm)
- [x] [test_polyglot_dispatch.scm](../../../../tests/compiler/test_polyglot_dispatch.scm)
- [x] `lib/proteus/contrib/{sha256,lz4,json}/portable.sld`（再生成同期）
- [x] [README.md](../../README.md)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
- [`#1420`](./1420-playground-scheme-backend-stdlib-calls-vm-execution-error.md)（`5f0bebf`）で [`180b_scheme_isel.scm`](../../../../src/backends/scheme/180b_scheme_isel.scm) の `%str-ref` を全モード統一 `(+ s_<lbl> 11)` へ変更し、`180a_scheme_runtime.scm` / `180_backend_scheme.scm` を更新した際、旧 `(+ s_... 3)` 期待アサーション 2 箇所および事前生成 `lib/proteus/contrib/*/portable.sld` 3 ファイルが未同期のままだった。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: なし。
* **恒久対策 (Permanent Fix)**:
  1. [`test_scheme_backend_s1.scm`](../../../../tests/backend/test_scheme_backend_s1.scm) および [`test_polyglot_dispatch.scm`](../../../../tests/compiler/test_polyglot_dispatch.scm) の期待値を統一 `+11` へ更新する。
  2. `PROTEUS_OFFLINE=1 bash scripts/gen_c_derived_sld.sh --build` で `lib/proteus/contrib/{sha256,lz4,json}/portable.sld` を再生成して SHA-256 を同期する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1426-resync-scheme-str-ref-tests-and-contrib-sld`

1. 2 テストファイルの `(+ s_... 3)` 期待値を `(+ s_... 11)` へ更新。
2. `PROTEUS_OFFLINE=1 bash scripts/gen_c_derived_sld.sh --build` で `contrib/*/portable.sld` 再生成。
3. `test_scheme_backend_s1`・`test_polyglot_dispatch`・`test_c_derived_sld_factory`・`test_dual_mode_sld`・`test_backend_dce_ratchet`・`pre-commit` を検証し、コミット・マージ・プッシュ後に CI 全 4 ジョブ `success` を確認する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `make test_scheme_backend_s1 test_polyglot_dispatch test_c_derived_sld_factory test_dual_mode_sld test_backend_dce_ratchet` がすべて 100% PASS すること
- [x] `bash .githooks/pre-commit` が PASS すること
- [x] プッシュ後の GitHub Actions で全ワークフロー・全 4 ジョブが `success` になること

---

## 7. 実装結果・検証エビデンス
- ローカル修復対象 5 スイート＋`pre-commit`: すべて PASS（詳細出力はコミット前検証で確認）
