---
ID: 1444
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Axiom bv_solver / bv_search のディスク永続化 LRAT キャッシュ ＆ 小ビット幅 CEGAR 反例先行・Word-level 簡約高速化 (ID: 1444)

## 1. 概要 / Summary
純粋 Scheme CDCL ソルバ（[bv_search.scm](../../src/axiom/equiv/bv_search.scm)）は 64-bit `imul` / `udiv` / `sdiv` や多段分岐が絡むと bit-blasting の節数が急増し予算超過になりやすい。また #1343 のインクリメンタル LRAT キャッシュはプロセス内メモリ（上限 256 件）のみでビルドを跨いで再利用できない。ディスク永続化 LRAT キャッシュ（`build/axiom-lrat-cache/`）を導入して TCB の [lrat_checker.scm](../../src/axiom/equiv/lrat_checker.scm) で再検証するだけの高速経路を構築するとともに、小ビット幅反例先行（8→16→64-bit CEGAR）と Word-level 簡約を追加し、CI および `--tv-pass` の検証速度・証明成功率を強化する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md](../designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
  - [Issue #1343 (BV Solver Div/Rem/SIMD/FP and Incremental LRAT Cache)](closed/1000-1499/1343-axiom-bv-solver-div-rem-simd-fp-and-incremental-lrat.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm)
- [ ] [bv_search.scm](../../src/axiom/equiv/bv_search.scm)
- [ ] [lrat_checker.scm](../../src/axiom/equiv/lrat_checker.scm)
- [ ] [cert_export.scm](../../src/axiom/cert_export.scm)
- [ ] [proof_verifier.scm](../../src/axiom/proof_verifier.scm)
- [ ] [module_header.scm](../../src/core/module_header.scm)
- [ ] [test_axiom_bv_solver.scm](../../tests/axiom/test_axiom_bv_solver.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1444-axiom-persistent-lrat-cache-and-cegar-bv`

1. <!-- polish-issue フェーズで詳細化 -->

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] <!-- polish-issue フェーズで詳細化 -->
