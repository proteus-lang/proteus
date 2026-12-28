---
ID: 1301
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] 最適化基盤 Phase O5: 選択的 Graph Coloring レジスタ割付・基本ブロック DAG 命令スケジューリング＆宣言的 Peephole + Axiom 等価性完結 (ID: 1301)

## 1. 概要 / Summary
バックエンド層のコード品質を完成させるため、**選択的 Graph Coloring レジスタ割付**・**基本ブロック DAG 命令スケジューリング**・**宣言的 Picopass Peephole + 内蔵 Axiom 等価性保証** を導入する（**最適化基盤 Phase O5**）。

- **適応型レジスタ割付（[133c_lir_regalloc.scm](../../src/lir/133c_lir_regalloc.scm)）**: `-O1` や干渉グラフ予算超過の大型関数では高速 Linear Scan を維持しつつ、`-O2` / ホット関数では **Chaitin-Briggs 干渉グラフ彩色** を選択適用し、ループ変数の Callee-saved ピン留め強化とスピル削減を図る（[Issue #1294](./closed/1000-1499/1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md) の記号的レジスタ割付事後チェッカーで正当性保証）。
- **基本ブロック DAG 命令スケジューリング（`src/backends/x86_64/143e_x86_sched.scm` 等）**: 構造化 `L_asm_x86` / `L_asm_aarch64` 上でメモリバリア・フラグ依存・`%inline-asm` Fail-Closed 境界を厳守した軽量リストスケジューリングを行い、レジスタ圧力を悪化させずにロード／ALU レイテンシを隠蔽する。
- **宣言的 Picopass Peephole ＋ Axiom 等価性完結**: [143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) の主要窓規則の `define-picopass` + `fuse-window-rules` 化を完了させ、外部 Z3 非依存の内蔵 Axiom（[peephole_exhaustive_verifier.scm](../../src/core/verify/peephole_exhaustive_verifier.scm) + [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm) + Verified AI Superopt）で数学的等価性を保証する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-12 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ Axiom 統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 前提 Issue:
  - [Issue #1297 (Phase O1: 6 大モノリス Pass の Nanopass / Picopass 分割)](./1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)
  - [Issue #1294 (IR 検証 Phase V2: MIR/LIR 事後チェッカー＆Axiom 自動検証ブリッジ)](./closed/1000-1499/1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [133c_lir_regalloc.scm](../../src/lir/133c_lir_regalloc.scm)
- [ ] [143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm)
- [ ] [143d_x86_cfg_liveness.scm](../../src/backends/x86_64/143d_x86_cfg_liveness.scm)
- [ ] `src/backends/x86_64/143e_x86_sched.scm`（新規）
- [ ] [peephole_exhaustive_verifier.scm](../../src/core/verify/peephole_exhaustive_verifier.scm)
- [ ] [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm)
- [ ] [tests/backend/](../../tests/backend/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1301-opt-o5-coloring-sched-declarative-peephole`

> （`polish-issue` フェーズで詳細化予定）

1. `133c_lir_regalloc.scm` に予算制御付き Chaitin-Briggs 干渉グラフ彩色パスを追加し、Linear Scan との適応切替と `#1294` 事後チェッカー検証を接続する。
2. `143e_x86_sched.scm`（および将来 `153b_aarch64_sched.scm`）に基本ブロック内データ依存 DAG リストスケジューラを実装する（フラグ・メモリバリア・`%inline-asm` 保存必須）。
3. `143c_x86_peephole_reg_mem.scm` の残存定型窓規則を `define-picopass` + `fuse-window-rules` へ移行し、`peephole_exhaustive_verifier.scm` + `bv_solver.scm` による自動等価性検証へ接続する。
4. `test_backend_4way_diff` / `test_csmith_emi_diff` / `test_lua_e2e` / 大型 TU RSS 予算で回帰と改善効果を確認する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 適応型 Graph Coloring・DAG 命令スケジューリング・宣言的 Picopass Peephole が `#1294` 事後チェッカーおよび内蔵 Axiom 検証を PASS すること
- [ ] `test_backend_4way_diff`、`test_csmith_emi_diff`、`test_c99_large_tu_budget` / `test_cpython_tu_budget`、`test_lua_e2e` が PASS すること
- [ ] `make check_scheme_no_diff`（0 diff）および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
