---
ID: 1359
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Axiom equiv パス別ハイブリッド翻訳検証モード（--tv-pass=128,132c,133: Reference VM Prefilter → 記号実行・LRAT 等価証明の 2 段階自動 TV） (ID: 1359)

## 1. 概要 / Summary
現状のパス検証（`test_pass_vm_tv` や `--verify-ir`）は、構造不変条件チェックまたは小規模フィクスチャに対する Reference VM 実行テストに留まっており、実プログラムのコンパイル時に **Pass 128（[128_lir_branch_fusion.scm](../../src/lir/128_lir_branch_fusion.scm)）・Pass 132c（[132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)）・Pass 133（[133_lir_peephole.scm](../../src/lir/133_lir_peephole.scm)）** 等の変換前後 `(before-lir, after-lir)` を自動的に等価性証明する **オンライン翻訳検証（Translation Validation）モード** が [pass_manager.scm](../../src/core/pass_manager.scm) に統合されていない。

本 Issue では、オプトイン CLI **`--tv-pass=<pass-list>`** を実装し、対象パスの入出力関数ペアに対し、
1. **Stage 1（ミリ秒高速フィルタ）**: [prefilter.scm](../../src/axiom/equiv/prefilter.scm)（Reference VM 境界値＋乱数差分ファジング）で明白なミスコンパイルを即座に弾き、
2. **Stage 2（全入力数学証明）**: `L_lir_core` 適格関数について [kernel.scm](../../src/axiom/equiv/kernel.scm) ＋ [normalize.scm](../../src/axiom/equiv/normalize.scm) ＋ [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm)（LRAT 検証）による翻訳検証を自動実行するハイブリッド TV パイプラインを構築する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1042 (LIR VM Differential Prefilter & CEX Cross-Check)](./closed/1000-1499/1042-integrate-lir-vm-differential-prefilter-and-counterexample-crosscheck.md)
  - [pass_manager.scm](../../src/core/pass_manager.scm)
  - [prefilter.scm](../../src/axiom/equiv/prefilter.scm)
- 連携 Issue:
  - [Issue #1357 (O(1) Hash-Consing DAG ＆ キャリー正規化)](./closed/1000-1499/1357-axiom-equiv-o1-hash-consing-dag-and-carry-normalizer.md)
  - [Issue #1343 (bv_solver / symexec の演算カバレッジ拡張 ＆ LRAT キャッシュ)](./closed/1000-1499/1343-axiom-bv-solver-div-rem-simd-fp-and-incremental-lrat.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [pass_manager.scm](../../src/core/pass_manager.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [prefilter.scm](../../src/axiom/equiv/prefilter.scm)
- [ ] [kernel.scm](../../src/axiom/equiv/kernel.scm)
- [ ] [128_lir_branch_fusion.scm](../../src/lir/128_lir_branch_fusion.scm)
- [ ] [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)
- [ ] [133_lir_peephole.scm](../../src/lir/133_lir_peephole.scm)
- [ ] `tests/axiom/test_pass_hybrid_tv.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1359-axiom-equiv-per-pass-hybrid-tv`

> （`polish-issue` フェーズで詳細化予定）

1. [pass_manager.scm](../../src/core/pass_manager.scm) に変換前後スナップショットを取得してハイブリッド翻訳検証を実行するフックを設け、`--tv-pass=128,132c,133|all`（および `--tv-strict` / `--tv-budget-ms`）を `proteus` / `proteus-cc` へ追加する（CWE-20 引数検証付き、既定 OFF で通常ビルドへの影響ゼロ）。
2. 各関数に対して Stage 1（VM Prefilter）→ Stage 2（記号 DAG + BV/LRAT 証明）を実行し、統計（`proved` / `vm-only-unsupported-op` / `timeout-unknown` / `counterexample-failed`）を出力する。
3. 意図的なバグ注入テスト（Pass 133 の誤書き換え等）が Stage 1 または Stage 2 で具体反例付き失敗を報告すること、および Lua/Scheme 代表関数で誤検知ゼロで完走することを検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `proteus --tv-pass=128,132c,133` および `proteus-cc --tv-pass=132c,133` が実プログラムに対してハイブリッド 2 段階翻訳検証を実行し、統計サマリーを出力できること
- [ ] 意図的に注入した誤最適化（境界条件ミス・符号ミス）を具体反例 `(diagnostic ...)` 付きで確実に検出・停止すること
- [ ] `--tv-pass` 未指定時の通常ビルドと出力が 1 ビットも変わらないこと（`make check_scheme_no_diff` 0 diff）
- [ ] `make test_axiom_prefilter`、`make verify_kernel_boundary`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
