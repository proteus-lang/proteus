---
ID: 1445
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Axiom define-semantics による本番 lir_semantics.scm / symexec.scm / smtlib2_export.scm コア命令意味論の SSOT 段階移行 (ID: 1445)

## 1. 概要 / Summary
#1340 で導入した宣言的操作意味論 DSL（[semantics_dsl.scm](../../src/axiom/semantics_dsl.scm)）は現状テスト用パイロット 12 命令に留まっており、本番の [lir_semantics.scm](../../src/lir/lir_semantics.scm)・[symexec.scm](../../src/axiom/equiv/symexec.scm)・[smtlib2_export.scm](../../src/axiom/smtlib2_export.scm) は手書きで多重管理されている。コア命令群（ALU・シフト・比較・分岐・拡張・メモリ）の意味論定義を `define-semantics` へ段階移行し、参照 VM・記号実行器・SMT-LIB2 輸出の意味論ドリフトを構造的に根絶する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1340 (define-semantics Declarative DSL and Oracle/VC Gen)](closed/1000-1499/1340-axiom-define-semantics-declarative-dsl-and-oracle-vc-gen.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [semantics_dsl.scm](../../src/axiom/semantics_dsl.scm)
- [ ] [lir_semantics.scm](../../src/lir/lir_semantics.scm)
- [ ] [symexec.scm](../../src/axiom/equiv/symexec.scm)
- [ ] [smtlib2_export.scm](../../src/axiom/smtlib2_export.scm)
- [ ] [test_define_semantics_ssot.scm](../../tests/axiom/test_define_semantics_ssot.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1445-axiom-define-semantics-production-ssot`

1. <!-- polish-issue フェーズで詳細化 -->

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] <!-- polish-issue フェーズで詳細化 -->
