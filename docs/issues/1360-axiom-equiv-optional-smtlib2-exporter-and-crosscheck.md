---
ID: 1360
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Axiom equiv 非 TCB オプション SMT-LIB2（QF_ABV）VC エクスポータ ＆ 外部ソルバ（Z3 / Bitwuzla）交差検証ハーネス (ID: 1360)

## 1. 概要 / Summary
Proteus Axiom はゼロ外部ソルバ依存（純粋 Scheme の [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm) ＋ [lrat_checker.scm](../../src/axiom/equiv/lrat_checker.scm)）を大原則としている。一方、以下の 2 つのユースケースでは、標準フォーマット **SMT-LIB2（`QF_BV` / `QF_ABV`）** へのオプション出力（ strictly NON-TCB、常時依存ゼロ）が大きな価値を持つ。

1. **内蔵ビットブラスタ自体の独立交差検証**: `bv_solver.scm` のビットベクトル論理式エンコードにバグがないことを、オフライン監査や CI の任意ジョブで外部 SMT ソルバ（Z3 / Bitwuzla / CVC5 等）の結果と突合検証できる。
2. **内蔵コンフリクト予算超過時の高度診断**: 64 ビット非線形乗除算や大規模配列 Read-over-Write など `*axiom-bv-max-conflicts*` を超えて `'unknown` となった検証条件（VC）を `.smt2` としてダンプし、開発者や研究者が外部ツールで原因分析・補題設計を行える。

本 Issue では、TCB カーネルへ一切依存を増やさずに記号 VC を標準 SMT-LIB2 へシリアライズするエクスポータと、任意の外部ソルバ交差検証テストハーネスを実装する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm)
  - [symexec.scm](../../src/axiom/equiv/symexec.scm)
  - [normalize.scm](../../src/axiom/equiv/normalize.scm)
- 関連 Issue:
  - [Issue #1347 (外部独立監査向け LRAT / Lean 4 Proof Certificate 輸出)](./closed/1000-1499/1347-axiom-lean4-and-lrat-independent-certificate-export-audit.md)
  - [Issue #1343 (bv_solver / symexec の演算カバレッジ拡張)](./closed/1000-1499/1343-axiom-bv-solver-div-rem-simd-fp-and-incremental-lrat.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/axiom/smtlib2_export.scm`（新規：非 TCB の `QF_BV` / `QF_ABV` SMT-LIB2 シリアライザ）
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [proof_verifier.scm](../../src/axiom/proof_verifier.scm)
- [ ] `tests/axiom/test_axiom_smtlib2_export.sh`（新規：構文・決定性検証＋外部ソルバ存在時の交差検証）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1360-axiom-equiv-smtlib2-exporter`

> （`polish-issue` フェーズで詳細化予定）

1. 非 TCB モジュール `src/axiom/smtlib2_export.scm` を実装し、`sym-add`/`sym-sub`/`sym-mul`/`sym-and`/`sym-or`/`sym-xor`/`sym-shl`/`sym-shr`/`sym-sar`/`sym-cmp`/`sym-load`/`sym-store` およびパス条件・事前条件を標準 SMT-LIB2（`QF_BV` / `QF_ABV` の `(Array (_ BitVec 64) (_ BitVec 64))`）へ決定論的に変換する（識別子エスケープによる SMT インジェクション防止：CWE-20 / CWE-74）。
2. `--emit-smt2 <path>`（CWE-22 安全パス検証付き）とライブラリ関数 `(equiv-vc->smtlib2-string ...)` を提供し、通常ビルド・テストに外部ソルバ依存を一切持ち込まない。
3. 出力された `.smt2` の S 式構文・型整合性チェック（常時実行）に加え、`z3` または `bitwuzla` が環境に存在する場合に内蔵 `bv_solver.scm` と SAT/UNSAT 判定を自動交差比較するテストハーネスを整備する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `QF_BV`（算術・ビット演算）および `QF_ABV`（記号メモリ Read-over-Write）の VC が決定論的かつ妥当な SMT-LIB2 ファイルとして出力されること
- [ ] 外部ソルバ不在環境でも全ビルド・全テストが 100% PASS し、外部ソルバ存在環境では内蔵 `bv_solver.scm` との交差検証が 0 不一致で PASS すること
- [ ] 識別子エスケープおよび出力パス検証（CWE-22 / CWE-74）の負例テストが PASS すること
- [ ] `make verify_kernel_boundary`（TCB 依存 0 増）、`make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
