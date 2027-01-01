---
ID: 1346
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] Axiom PCO 封印の Phase O4（SLP ベクトル化）・O5（宣言的 Peephole 網羅 LRAT 検証）・自動 Superopt ループへの全面接続 (ID: 1346)

## 1. 概要 / Summary
[Issue #1311](./1311-pco-auto-seal-contract-emission-e2e-pipeline.md) で確立した偽造不能シール（`*proof-seal-cap*` / `%proof-seal`）を、Phase O4 SLP ベクトル化・Phase O5 宣言的 Peephole 網羅 LRAT 検証ゲート・Verified Superopt E2E パイプラインへ全面接続した。

1. **Phase O4 SLP ベクトル化 PCO 消費**: [132c7_mir_slp_vec.scm](../../../../src/lir/132c7_mir_slp_vec.scm) の `%slp-addrs-proved-disjoint?` が `pco-bases-non-overlapping?` 消費成功時に `pco-alias`（`*proof-stats*` スロット 7）を計上し、未封印/偽造シール時は保守的ガードを維持（CWE-807 Fail-Closed）。
2. **Phase O5 宣言的 Peephole 網羅 LRAT 検証ゲート**: [test_compiler.mk](../../../../mk/test_compiler.mk) に `verify_all_peephole_rules_axiom` を新設し、全 **51 規則** が W=4/W=8/BV64+LRAT で PASS することを検証（意図的バグ規則 `add -> sub` で反例検出）。
3. **Verified Superopt E2E パイプライン**: [test_pco_o4_o5_superopt_e2e.scm](../../../../tests/axiom/test_pco_o4_o5_superopt_e2e.scm) で正当パッチ受理／誤パッチ・偽造パッチ Fail-Closed 拒否を実証。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1311 (PCO 自動発行↔消費 E2E パイプライン)](./1311-pco-auto-seal-contract-emission-e2e-pipeline.md)
  - [peephole_exhaustive_verifier.scm](../../../../src/core/verify/peephole_exhaustive_verifier.scm)
  - [patch_apply.scm](../../../../src/axiom/equiv/patch_apply.scm)
- 前提・連携 Issue:
  - [Issue #1300 (最適化基盤 Phase O4: MIR ループ展開・SLP 自動ベクトル化)](./1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)
  - [Issue #1301 (最適化基盤 Phase O5: グラフ彩色・DAG スケジュール・宣言的ピープホール)](./1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)
  - [Issue #1343 (bv_solver / symexec の演算カバレッジ拡張 ＆ LRAT キャッシュ)](./1343-axiom-bv-solver-div-rem-simd-fp-and-incremental-lrat.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [132c7_mir_slp_vec.scm](../../../../src/lir/132c7_mir_slp_vec.scm) — `pco-bases-non-overlapping?` 消費成功時の `pco-alias`（スロット 7）計上
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) — `verify_all_peephole_rules_axiom` および `test_pco_o4_o5_superopt_e2e` ターゲット配線・`LINT_SEXPR` 追加
- [x] [test_pco_o4_o5_superopt_e2e.scm](../../../../tests/axiom/test_pco_o4_o5_superopt_e2e.scm)（新規） — O4/O5/Superopt E2E テスト（**16/16 PASS**）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1346-axiom-pco-o4-o5-superopt-integration`

### 4.1 セキュリティ・TCB 不変条件（CWE-807 / CWE-345）
- 偽造 `%proof-seal` / `:restrict` / `:bounds-checked` は `pco-validate-ir-seals` / `pco-fn-disjoint-base-pairs` / `axiom-verify-and-seal-patch-bundle` で Fail-Closed 拒否。
- O5 宣言的ピープホール全 51 規則は `bv_solver.scm` ＋ `lrat_checker.scm` による UNSAT 証明通過必須。
- 既存 12 PCO JSON フィールド・`check_scheme_no_diff`（0 diff）を完全維持。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] O4 SLP ベクトル化が正当 Axiom 非重複封印を消費して `pco-alias` を計上し、未封印/偽造シールでは保守的ガードを維持
- [x] `make verify_all_peephole_rules_axiom` で O5 宣言的ピープホール全 **51 規則** が W4/W8/BV64+LRAT で PASS（意図的バグ規則で `counterexample` 検出）
- [x] `make test_pco_o4_o5_superopt_e2e`（**16/16 PASS**）・`make test_peephole_exhaustive`（**24/24 PASS**）・`make test_axiom_superopt_pipeline`（**48/48 PASS**）
- [x] `make verify_kernel_boundary`・`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）・`make test_verify_regression`（**73/73 PASS**）・`./bootstrap.sh`（Stage 0a 0 violations, 0c **83/83**, `stage2-modular == stage3-modular` SHA-256: `d6057839a31cbbe38f1409a89e1bbb7c8ff23ec44898dcf10d983938e06006d5`, `15,862,144 B`）・`bash .githooks/pre-commit` がすべて PASS

---

## 6. 完了記録 / Verification Results (2027-01-01)
- `make verify_all_peephole_rules_axiom`: **PASS** (`((count . 51) (w4-ok . 51) (w8-ok . 51) (bv64-ok . 51))`)
- `make test_pco_o4_o5_superopt_e2e`: **16/16 PASS**
- `make test_peephole_exhaustive`: **24/24 PASS**
- `make test_axiom_superopt_pipeline`: **48/48 PASS**
- `./bootstrap.sh && make -j4 jit cng vm && make sync_public_claims`: **PASS**（`bin/proteus-boot` SHA-256: `d6057839a31cbbe38f1409a89e1bbb7c8ff23ec44898dcf10d983938e06006d5`）
- `make verify_kernel_boundary`: **PASS**
- `bash .githooks/pre-commit`: **PASS**（S 式 805 ファイル, R7RS 202 `.sld` / 86 `.scm`, markdown links 110 ファイル 0 errors）
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: 0 diff）
- `make test_verify_regression`: **73/73 PASS**
