---
ID: 1358
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Axiom equiv 事前条件付き書き換え補題 DSL (define-rewrite-lemma ...) ＆ bv_solver / LRAT による補題健全性自動証明ゲート (ID: 1358)

## 1. 概要 / Summary
現行の [normalize.scm](../../src/axiom/equiv/normalize.scm)（L40）には無条件の 3 引数登録関数 `(proof-register-rewrite-lemma! name lhs rhs)` のみが存在し、以下の重要な課題がある。

1. **事前条件付き補題が記述できない**: 実用的なビット演算・飽和演算・整数変換の最適化（例：`0 <= x < 2^16` のときだけ成り立つ変形や、非負整数でのシフトと除算の等価性）に必要な `#:when <precondition>` ガード付き補題を表現・適用できない。
2. **補題自体の健全性（Soundness）が自動検査されていない**: ユーザーや AI エージェントが誤った書き換え補題を登録した場合、そのまま正規化へ適用されると偽の等価性証明（健全性崩壊）を引き起こすリスクがある。

本 Issue では、事前条件付き **`(define-rewrite-lemma name (forall (x ...) #:when pre (= lhs rhs)))`** DSL を実装し、登録時に必ず内蔵 [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm) ＋ [lrat_checker.scm](../../src/axiom/equiv/lrat_checker.scm) で `pre => (lhs = rhs)` の妥当性を自動証明（失敗時は反例付き拒否）する健全性ゲートを構築する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [normalize.scm](../../src/axiom/equiv/normalize.scm)
  - [audit.scm](../../src/axiom/equiv/audit.scm)
  - [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm)
- 連携 Issue:
  - [Issue #1343 (bv_solver / symexec の演算カバレッジ拡張)](./closed/1000-1499/1343-axiom-bv-solver-div-rem-simd-fp-and-incremental-lrat.md)
  - [Issue #1356 ((proteus axiom equiv) R7RS 汎用ライブラリ化)](./closed/1000-1499/1356-proteus-axiom-equiv-standalone-r7rs-library-api.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [normalize.scm](../../src/axiom/equiv/normalize.scm)
- [ ] [audit.scm](../../src/axiom/equiv/audit.scm)
- [ ] [kernel.scm](../../src/axiom/equiv/kernel.scm)
- [ ] [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm)
- [ ] [proof_verifier.scm](../../src/axiom/proof_verifier.scm)
- [ ] `tests/axiom/test_axiom_rewrite_lemmas.scm`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1358-axiom-guarded-rewrite-lemma-dsl`

> （`polish-issue` フェーズで詳細化予定）

1. `(define-rewrite-lemma name (forall (x ...) [#:when pre] (= lhs rhs)))` の構文検証・パターンマッチ・捕獲回避代入を実装し、適用時には現在のパス条件・Unary Facts が `pre` を含意することを検査した箇所でのみ書き換えを発火させる。
2. TCB カーネル登録前に [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm) ＋ LRAT チェッカで `pre => (lhs = rhs)` を自動証明し、未証明または反例がある補題は `AXIOM-LEMMA-UNSOUND`（CWE-345）で Fail-Closed 拒否する（空虚な事前条件 `pre = false` は [audit.scm](../../src/axiom/equiv/audit.scm) の SAT チェックで拒否）。
3. 補題適用による無限書き換えループ（例：`a + b -> b + a`）をステップ予算と有向簡約チェックで防ぐ（CWE-400 / CWE-835）。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 事前条件付き補題（例：`0 <= x < 65536` でのビットトリック・飽和演算）が `pre` 成立パスでのみ適用され、不成立パスでは適用されないこと
- [ ] 誤った補題および矛盾事前条件（空虚真）を持つ補題が `AXIOM-LEMMA-UNSOUND` と具体反例で確実に拒否されること
- [ ] 循環書き換え補題がステップ予算内で安全に停止（Fail-Closed）すること
- [ ] `make test_axiom_audit`、`make test_axiom_kernel`、`make verify_kernel_boundary`、`./bootstrap.sh` がすべて PASS すること
