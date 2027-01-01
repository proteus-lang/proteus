---
ID: 1343
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] Axiom bv_solver / symexec の演算カバレッジ拡張（除算・剰余・多幅 sext/zext・128-bit SIMD・FP ビット等価）＆ インクリメンタル LRAT キャッシュ (ID: 1343)

## 1. 概要 / Summary
[bv_solver.scm](../../../../src/axiom/equiv/bv_solver.scm) と [lrat_checker.scm](../../../../src/axiom/equiv/lrat_checker.scm)（[Issue #1040](./1040-implement-pure-scheme-bv-cdcl-solver-and-counterexample-gen.md) / [Issue #1058](./1058-split-bv-solver-into-untrusted-search-and-minimal-lrat-checker.md)）により、外部 Z3 ゼロ依存かつ LRAT 検証付きの純粋 Scheme ビットベクトル決定手続きが稼働している。

本 Issue ではこれらを拡張し、LRAT による TCB 健全性を 100% 維持したまま、異幅拡張（`trunc`/`zext`/`sext`）、符号付き/無し除算・剰余（`udiv`/`urem`/`sdiv`/`srem`）、128-bit SIMD レーン分解演算（`v64-add-i32x2`/`v64-sub-i32x2`/`v64-add-i16x4`/`v64-splat-i32` ＋ `axiom-bv-check-v128-equiv`）、IEEE-754 ビット演算（`f64-neg`/`f64-abs`/`f64-copysign`）、および LRAT 再検証必須のインクリメンタル LRAT キャッシュを実装した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1040 (Pure Scheme BV CDCL Solver & Counterexample Gen)](./1040-implement-pure-scheme-bv-cdcl-solver-and-counterexample-gen.md)
  - [Issue #1058 (Split BV Solver into Untrusted Search & Minimal LRAT Checker)](./1058-split-bv-solver-into-untrusted-search-and-minimal-lrat-checker.md)
- 連携 Issue:
  - [Issue #1300 (最適化基盤 Phase O4: ループ展開・SLP 自動ベクトル化)](./1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)
  - [Issue #1301 (最適化基盤 Phase O5: グラフ彩色・DAG スケジュール・宣言的ピープホール)](./1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)
  - [Issue #1346 (Axiom PCO の O4/O5・Superopt 全面接続)](../../1346-axiom-pco-compiler-pass-integration-for-o4-o5-and-codegen.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [bv_solver.scm](../../../../src/axiom/equiv/bv_solver.scm) — `trunc`/`sext`/`zext`、`udiv`/`urem`/`sdiv`/`srem`、128-bit レーン分解 SIMD、IEEE-754 ビット演算（`f64-neg`/`f64-abs`/`f64-copysign`）のビットブラスト＆64-bit 具体評価器 `%bv-eval-u64`、および LRAT 再検証必須のインクリメンタル LRAT キャッシュ
- [x] [symexec.scm](../../../../src/axiom/equiv/symexec.scm) — `proof-sym-step` への `sdiv`/`udiv`/`srem`/`urem`/`sext`/`zext`/`trunc`/SIMD/FP ビット演算シンボル項出力の追加
- [x] [lrat_checker.scm](../../../../src/axiom/equiv/lrat_checker.scm) — 読み取り専用 TCB 検証器（緩和ゼロ、改ざんキャッシュを必ず Fail-Closed 拒否）
- [x] [module_header.scm](../../../../src/core/module_header.scm) — `axiom-bv-check-v128-equiv` および `axiom-lrat-cache-*` のエクスポート追記
- [x] [test_axiom_bv_solver.scm](../../../../tests/axiom/test_axiom_bv_solver.scm) — Group 6 追加（**70/70 PASS**）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1343-axiom-bv-solver-div-simd-and-lrat-cache`

### 4.1 セキュリティ・TCB 不変条件（CWE-345 / CWE-400 / CWE-681）
- **キャッシュ済み LRAT 証明の不信検証 (CWE-345)**: キャッシュヒット時も探索器（`bv_search.scm`）を省略するのみで、`lrat-verify-unsat-detailed` による完全再検証を必須化。改ざん検出時は Fail-Closed（`'unknown` / `lrat-verification-failed` / `tamper-rejected` 増加）。
- **除算・境界値の厳密意味論 (CWE-681)**: `udiv`/`urem`/`sdiv`/`srem` は 1-bit `rem-ovf` 桁上がり付き復元型除算回路と `%bv-eval-u64` で `b == 0` ガードおよび `INT64_MIN / -1` を厳密モデル化（ホスト UB ゼロ）。
- **有界リソース管理 (CWE-400)**: LRAT キャッシュ件数を `*axiom-lrat-cache-max-entries*` (`256`) で上限制御。
- **自己ホスティング・TCB 境界**: 外部プロセス/ソルバ依存ゼロ、ローカル `set!` ゼロ、2 引数 `+`/`*` のみ、`lint_sexpr` 準拠。

### 4.2 完了内容
1. `src/axiom/equiv/bv_solver.scm` に `trunc`/`zext`/`sext`（8/16/32/64-bit）、`udiv`/`urem`/`sdiv`/`srem`（2 の冪高速経路・`b == 0`・`INT64_MIN / -1`）、`v64-add-i32x2`/`v64-sub-i32x2`/`v64-add-i16x4`/`v64-splat-i32`＋`axiom-bv-check-v128-equiv`、`f64-neg`/`f64-abs`/`f64-copysign`、および `*axiom-lrat-cache*` 系 API（`axiom-lrat-cache-reset!`/`axiom-lrat-cache-stats`/`axiom-lrat-cache-corrupt-for-test!`）を実装。
2. `src/axiom/equiv/symexec.scm` の `proof-sym-step` に該当シンボル項出力を追加し、`src/core/module_header.scm` に公開シンボル 4 件を追記。
3. `tests/axiom/test_axiom_bv_solver.scm` に Group 6（6.1〜6.5）を追加し、正例・反例・探索スキップ・改ざん拒否を網羅検証。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `make test_axiom_bv_solver`（**70/70 PASS**）および `make test_axiom_kernel`（**42/42 PASS**）が 100% PASS し、除算・剰余（強度低減・`b == 0`・`INT64_MIN / -1`）・異幅拡張・128-bit SIMD レーン等価・IEEE-754 ビット演算の正例証明と負例反例がすべて確認できること
- [x] キャッシュ済み LRAT 証明の再検証時に `bv-search-solve` がスキップされること、および改ざんキャッシュが Fail-Closed 拒否（`'unknown`, `lrat-verification-failed`, `tamper-rejected > 0`）されること
- [x] `make verify_kernel_boundary`（`nm` ゼロ埋め込み・カーネル境界 0 違反）および `make lint_sexpr`（802 ファイル PASS）が PASS すること
- [x] `SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）・`make test_verify_regression`（**73/73 PASS**）・`./bootstrap.sh`（Stage 0a 0 violations, 0c **83/83**, `stage2-modular == stage3-modular` SHA-256: `7f0aa425e33aede270bf8430855312365868ebdbc617d56a4ea24184b1d1ebd0`, `15,814,816 B`）・`bash .githooks/pre-commit` が PASS すること

---

## 6. 完了記録 / Verification Results (2027-01-01)
- `make test_axiom_bv_solver`: **70/70 PASS**
- `make test_axiom_kernel`: **42/42 PASS**
- `./bootstrap.sh && make -j4 jit cng vm && make sync_public_claims`: **PASS**（`bin/proteus-boot` SHA-256: `7f0aa425e33aede270bf8430855312365868ebdbc617d56a4ea24184b1d1ebd0`）
- `make verify_kernel_boundary`: **PASS**
- `bash .githooks/pre-commit`: **PASS**（S 式 802 ファイル, R7RS 202 `.sld` / 86 `.scm`, markdown links 113 ファイル 0 errors）
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: 0 diff）
- `make test_verify_regression`: **73/73 PASS**
