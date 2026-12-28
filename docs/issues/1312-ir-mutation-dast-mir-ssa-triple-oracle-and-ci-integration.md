---
ID: 1312
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] IR 直接ミューテーション DAST の MIR SSA 対応・3 重オラクル化および CI 常設化 (ID: 1312)

## 1. 概要 / Summary
[Issue #1296](./closed/1000-1499/1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md) で新設した [test_ir_mutation_dast.scm](../../tests/lir/test_ir_mutation_dast.scm) は、`L_lir_core` に対する 4 種ミューテータ・`lir-peephole-optimize` / `lir-ebb-heap-cse`・`<lir-vm>` vs x86-64 突合（24 反復）・DDMin デルタシュリンカまでを実現している。

本 Issue では (1) `test_ir_mutation_dast_smoke` の CI 必須ゲート常設化、(2) 生成済み `build/ir_mutation_dast/native_check.c` の `gcc -O2` 実行による `<lir-vm>` × x86-64 × C99 の 3 重オラクル化、(3) `%block`＋ブロック引数形式の MIR SSA 直接ミューテータおよび [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm) 最適化検証・縮約への拡張を行う。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1293 (IR 検証 Phase V1: CI 統合＆ゼロ Gauche DAST)](./closed/1000-1499/1293-ir-verify-v1-ci-integration-zero-gauche-dast-and-verify-ir-cli.md)
  - [Issue #1296 (IR 検証 Phase V4: PCO ＆ IR 直接ミューテーション DAST)](./closed/1000-1499/1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [test_ir_mutation_dast.scm](../../tests/lir/test_ir_mutation_dast.scm)
- [ ] [fuzz_lir_differential.scm](../../tests/lir/fuzz_lir_differential.scm)
- [ ] [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [Makefile](../../Makefile)
- [ ] [ci.yml](../../.github/workflows/ci.yml)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1312-ir-mutation-dast-mir-ssa-and-ci`

> （`polish-issue` フェーズで詳細化予定）

1. `test_ir_mutation_dast_smoke` 内で既に生成している `build/ir_mutation_dast/native_check.c` を `gcc -std=c99 -O2` でコンパイル・実行し、`<lir-vm>` × x86-64 × C99 の 3 重オラクル一致を検証する。
2. `%block`＋ブロック引数形式の型保存 MIR SSA ミューテータを追加し、`mir-ssa-{licm,sccp,gvn,adce,loop-unswitch-bce}-optimize` を対象とした差動検証および DDMin 縮約（`<= 12` 命令）の故障注入自己テストを実装する。
3. [ci.yml](../../.github/workflows/ci.yml) へ `make test_ir_mutation_dast_smoke` を常設組み込みし、決定論シード・CWE-400 予算内で高速実行できるようにする。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `<lir-vm>` × x86-64 × C99（`gcc -O2`）の 3 重オラクル検証が `test_ir_mutation_dast_smoke` で PASS すること
- [ ] MIR SSA 直接ミューテータによる `132c` 最適化パス検証と故障注入シュリンク（`<= 12` 命令）が PASS すること
- [ ] `.github/workflows/ci.yml` に `test_ir_mutation_dast_smoke` が組み込まれ、`lint_sexpr`・`verify_zero_gauche` が PASS すること
