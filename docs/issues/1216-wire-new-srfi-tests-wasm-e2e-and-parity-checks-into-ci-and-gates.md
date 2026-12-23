---
ID: 1216
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] 新規 SRFI 21 テスト・コア 10 モジュール・Wasm E2E 群およびスタブパリティチェッカーの CI / 品質ゲート編入 (ID: 1216)

## 1. 概要 / Summary
本日追加されたテスト・検証ツール・新規コアモジュールが自動化ゲートから孤立している。

- **新規 SRFI テスト 21 本**（`tests/srfi/test_srfi_*.scm`）: `mk/test_runtime.mk`・`TEST_PARALLEL_TARGETS`・`.github/workflows/ci.yml` のいずれからも未参照。
- **新規 `lib/core/*.scm` 10 本**（`bisect`, `comparator_srfi228`, `compound`, `condition`, `dictionary`, `enum`, `fxmapping`, `iset`, `range`, `sicp`）: `mk/test_compiler.mk` の `lint_sexpr` 対象リストに含まれず監視外。
- **Wasm E2E 5 ターゲット ＆ パリティチェッカー**: `test_wasm_via_c_runtime_e2e`・`test_proteus_vm_wasm_e2e`・`test_proteus_compiler_wasm_e2e`・`test_wasm_linker_gc_sections_e2e`・`test_wasm_pipeline_parity_e2e` および `scripts/verify_wasm_stubs_parity.py`（#1204）が `.github/workflows/ci.yml`・`.githooks/pre-commit`・`Makefile` の `.PHONY` / `test_fast` に未編入。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [closed/1000-1499/1204-align-wasm-slim-compile-pipeline-and-feature-gate-stubs.md](closed/1000-1499/1204-align-wasm-slim-compile-pipeline-and-feature-gate-stubs.md)
  - [ci.yml](../../.github/workflows/ci.yml)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [Makefile](../../Makefile)
- [ ] [test_runtime.mk](../../mk/test_runtime.mk)
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [test_suites.mk](../../mk/test_suites.mk)
- [ ] [pre-commit](../../.githooks/pre-commit)
- [ ] [ci.yml](../../.github/workflows/ci.yml)
- [ ] [verify_wasm_stubs_parity.py](../../scripts/verify_wasm_stubs_parity.py)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1216-wire-srfi-tests-wasm-e2e-and-parity-checks-into-ci`

1. （`/polish-issue` フェーズで詳細化）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 新規 SRFI 21 本のテストターゲットが `mk/test_runtime.mk` および `TEST_PARALLEL_TARGETS` に編入されていること
- [ ] 新規 `lib/core/*.scm` 10 本が `lint_sexpr` の検査対象に含まれていること
- [ ] `scripts/verify_wasm_stubs_parity.py` と Wasm E2E 5 ターゲットが `.githooks/pre-commit` / `.github/workflows/ci.yml`（または適切なゲート）へ編入されていること
