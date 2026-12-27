---
ID: 1296
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] IR 検証 Phase V4: Axiom Proof-Carrying 最適化（%proof-seal 消費 BCE/Fuel/エイリアス除去）＆ 構造認識 IR 直接ミューテーション DAST (ID: 1296)

## 1. 概要 / Summary
検証結果をそのまま最適化性能と自動バグ発見力へ還元する **Proof-Carrying 最適化（PCO）** と **構造認識 IR 直接ミューテーション DAST** を導入する（IR 検証 **Phase V4**）。

- **Axiom Proof-Carrying 最適化（PCO）**: [kernel.scm](../../src/axiom/equiv/kernel.scm) が発行する偽造不能 `%proof-seal`（`*proof-seal-cap*`）および [typed_lir.scm](../../src/axiom/typed_lir.scm) の `define-lir-contract`（`:bounds-checked`, `:terminating`, `:meets-verified`, `non-overlapping?`）を MIR / LIR 最適化パス（[132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm), [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm)）が消費し、証明済みの冗長境界チェック（BCE）・NULL／タグチェック・エイリアスバリア・CTFE Fuel チェックを安全に除去する。偽造属性は従来どおり Fail-Closed（`PROOF-CWE-807` / `AXIOM-MEETS-003`）で拒否する。
- **構造認識 IR 直接ミューテーション DAST**: ソース生成型ファジング（`test_csmith_emi_diff.sh` / [test_self_dast.scm](../../tests/compiler/test_self_dast.scm)）に加え、HIR / MIR / LIR を直接変異させる型保存ファザ（SSA ブロック分割、EMI 死/生分岐注入、レジスタ圧力攪乱）を構築する。構造認識シュリンカにより最小再現ケースを `tests/lir/`・`tests/passes/` へ自動回帰固定できるようにする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§3〜§6）
- 前提 Issue:
  - [Issue #1294 (Phase V2: MIR/LIR 事後チェッカー＆実パス→Axiom 自動検証ブリッジ)](./1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)
  - [Issue #1295 (Phase V3: HIR 盲点の解消＆C99 sema 型付き AST / Self-SAST 監査)](./1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [kernel.scm](../../src/axiom/equiv/kernel.scm)
- [ ] [typed_lir.scm](../../src/axiom/typed_lir.scm)
- [ ] [proof_verifier.scm](../../src/axiom/proof_verifier.scm)
- [ ] [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)
- [ ] [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm)
- [ ] [fuzz_lir_differential.scm](../../tests/lir/fuzz_lir_differential.scm)
- [ ] [test_self_dast.scm](../../tests/compiler/test_self_dast.scm)
- [ ] [tests/axiom/](../../tests/axiom/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1296-ir-verify-v4-pco-and-ir-mutation-dast`

> （`polish-issue` フェーズで詳細化予定）

1. `132c_mir_ssa_opts.scm` / `133d_lir_c99_opt.scm` から `*proof-seal-cap*` 検証済みの `:bounds-checked` / `:terminating` / `:meets-verified` / `non-overlapping?` 情報を参照し、BCE・エイリアス解消・Fuel 除去を安全に実施する。
2. 偽造 `%proof-seal` や未検証属性を混入させた Fail-Closed 負例テスト（`PROOF-CWE-807` / `AXIOM-MEETS-003`）を拡充する。
3. HIR / MIR / LIR 型保存直接ミューテータ（SSA 分割・EMI 分岐注入・レジスタ圧力攪乱）と構造認識シュリンカを実装し、発見した最小再現ケースを回帰テストへ固定する手順を整備する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 検証済み `%proof-seal` を消費する BCE / エイリアス / Fuel 除去が動作し、偽造属性の Fail-Closed 負例テストが PASS すること
- [ ] 構造認識 IR 直接ミューテーション DAST ＆ シュリンカのスモークおよび故障注入自己テストが PASS すること
- [ ] `make check_scheme_no_diff`（0 diff）および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
