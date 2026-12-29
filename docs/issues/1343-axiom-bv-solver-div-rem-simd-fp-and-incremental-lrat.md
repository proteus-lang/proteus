---
ID: 1343
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Axiom bv_solver / symexec の演算カバレッジ拡張（除算・剰余・多幅 sext/zext・128-bit SIMD・FP ビット等価）＆ インクリメンタル LRAT キャッシュ (ID: 1343)

## 1. 概要 / Summary
[bv_solver.scm](../../src/axiom/equiv/bv_solver.scm) と [lrat_checker.scm](../../src/axiom/equiv/lrat_checker.scm)（[Issue #1040](./closed/1000-1499/1040-implement-pure-scheme-bv-cdcl-solver-and-counterexample-gen.md) / [Issue #1058](./closed/1000-1499/1058-split-bv-solver-into-untrusted-search-and-minimal-lrat-checker.md)）により、外部 Z3 ゼロ依存かつ LRAT 検証付きの純粋 Scheme ビットベクトル決定手続きが稼働している。

しかし現状のエンコーダおよび記号実行器（[symexec.scm](../../src/axiom/equiv/symexec.scm)）には以下の未対応領域があり、C99 最適化や Phase O4/O5（`#1300` / `#1301`）の書き換え規則が `'unknown` に落ちて検証できないケースがある。
- **未対応整数演算**: `sdiv` / `udiv` / `srem` / `urem`（定数除算のマジック乗算変換検証を含む）、および `sext` / `zext` / `trunc` の異幅ビットベクトル（8/16/32/64-bit 混在）の厳密ビットブラスト。
- **未対応ベクトル・浮動小数点**: Phase O4 の 128-bit SLP ベクトル命令（レーン分解によるビット等価性検証）および IEEE-754 浮動小数点（符号ビット反転・ビットコピー・NaN ペイロード保存）。
- **証明再利用の欠如**: ビルド・CI で同一の最適化規則・VC を毎回ゼロから CDCL 探索しており、キャッシュ済み LRAT 証明を [lrat_checker.scm](../../src/axiom/equiv/lrat_checker.scm) で高速再検証（ミリ秒単位）する仕組みがない。

本 Issue ではこれらを拡張し、LRAT による TCB 健全性を 100% 維持したまま検証可能範囲と検証スループットを大幅に引き上げる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1040 (Pure Scheme BV CDCL Solver & Counterexample Gen)](./closed/1000-1499/1040-implement-pure-scheme-bv-cdcl-solver-and-counterexample-gen.md)
  - [Issue #1058 (Split BV Solver into Untrusted Search & Minimal LRAT Checker)](./closed/1000-1499/1058-split-bv-solver-into-untrusted-search-and-minimal-lrat-checker.md)
- 連携 Issue:
  - [Issue #1300 (最適化基盤 Phase O4: ループ展開・SLP 自動ベクトル化)](./closed/1000-1499/1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)
  - [Issue #1301 (最適化基盤 Phase O5: グラフ彩色・DAG スケジュール・宣言的ピープホール)](./closed/1000-1499/1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)
  - [Issue #1346 (Axiom PCO の O4/O5・Superopt 全面接続)](./1346-axiom-pco-compiler-pass-integration-for-o4-o5-and-codegen.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm)
- [ ] [bv_search.scm](../../src/axiom/equiv/bv_search.scm)
- [ ] [lrat_checker.scm](../../src/axiom/equiv/lrat_checker.scm)
- [ ] [symexec.scm](../../src/axiom/equiv/symexec.scm)
- [ ] [normalize.scm](../../src/axiom/equiv/normalize.scm)
- [ ] `tests/axiom/test_axiom_bv_solver.scm`（拡充）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1343-axiom-bv-solver-div-simd-and-lrat-cache`

> （`polish-issue` フェーズで詳細化予定）

1. [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm) に `sext`/`zext`/`trunc`（8/16/32/64-bit）、除算・剰余（ゼロ除算ガードおよび `INT64_MIN / -1` 境界条件の正確なモデル化）、および 128-bit レーン分解 SIMD / IEEE-754 ビット演算エンコーダを追加する。
2. すべての新規エンコード経路でも「UNSAT は必ず [lrat_checker.scm](../../src/axiom/equiv/lrat_checker.scm) 通過必須」「SAT 反例は Reference VM でクロスチェック」の TCB 不変条件を維持する。
3. VC の正規化ハッシュをキーに LRAT 証明をキャッシュし、再実行時は探索器（`bv_search.scm`）を飛ばして LRAT 検証のみ（O(証明サイズ)）で完結する高速パスを導入する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 除算・剰余（定数除算強度低減含む）・異幅拡張・128-bit SIMD レーン等価の正例が LRAT 検証付きで UNSAT 証明され、誤最適化（オーバーフロー・符号ミス）に対して具体反例が返ること
- [ ] キャッシュ済み LRAT 証明の再検証が探索実行より大幅に高速であり、1 ビットでも改ざんした LRAT キャッシュが Fail-Closed 拒否されること
- [ ] `make test_axiom_bv_solver`、`make verify_kernel_boundary`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
