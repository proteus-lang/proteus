---
ID: 1446
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Axiom --superopt の静的コストモデル・Stage 5b 実測ベンチゲート・スライディングウィンドウ探索 ＆ 発見最適化の define-rewrite-lemma 自動還流 (ID: 1446)

## 1. 概要 / Summary
現状の [superopt_loop.scm](../../src/axiom/superopt_loop.scm) の内蔵 Proposer は固定パターン列挙に留まり、「等価証明は通るが性能・コードサイズが悪化するパッチ」を排除する静的コストモデルや、[patch_apply.scm](../../src/axiom/equiv/patch_apply.scm) の Stage 5b 統計ベンチマークゲートが CLI 既定導線に直結されていない。また発見した局所最適化が一回限りのパッチで終わっている。静的コストモデル・`--bench-gate`・2〜5 命令スライディングウィンドウ探索を追加し、証明済み最適化を一般化して #1358 の `define-rewrite-lemma` 形式へ自動出力・Peephole パスへ昇格できる還流パイプラインを構築する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md](../designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
  - [Issue #1358 (Guarded Rewrite Lemma DSL and Soundness Gate)](closed/1000-1499/1358-axiom-equiv-guarded-rewrite-lemma-dsl-and-soundness-gate.md)
  - [Issue #1361 (Autonomous Superopt CLI and Oracle Repair Loop)](closed/1000-1499/1361-axiom-equiv-autonomous-superopt-cli-and-oracle-repair-loop.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [superopt_loop.scm](../../src/axiom/superopt_loop.scm)
- [ ] [patch_apply.scm](../../src/axiom/equiv/patch_apply.scm)
- [ ] [normalize.scm](../../src/axiom/equiv/normalize.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [jit.scm](../../src/driver/jit.scm)
- [ ] [test_axiom_superopt_loop.scm](../../tests/axiom/test_axiom_superopt_loop.scm)
- [ ] [test_axiom_superopt_loop.sh](../../tests/axiom/test_axiom_superopt_loop.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1446-axiom-superopt-cost-model-and-lemma-promotion`

1. <!-- polish-issue フェーズで詳細化 -->

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] <!-- polish-issue フェーズで詳細化 -->
