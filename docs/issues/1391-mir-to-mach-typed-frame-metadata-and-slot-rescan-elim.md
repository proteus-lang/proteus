---
ID: 1391
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] `L_mir_ssa → L_lir_mach` 境界型メタデータ凍結による重複スロット型再スキャン撤廃 ＆ 幅認識 e-graph 拡張 (ID: 1391)

## 1. 概要 / Summary
`L_lir_mach` 以降は物理レジスタ再利用・部分レジスタ・ABI コピーが支配的になるため意図的に Untyped を保つ設計が自然である一方、現状は `L_mir_ssa` からの型情報が降格境界で破棄されるため、下流の 6 パス以上（`133a`, `133c`, `133c1`, `133c2_regalloc_global_callfree`, `133c2_regalloc_coloring`, `134`）が `lir-c99-safe-typed-int-slots` および `lir-c99-safe-typed-float-slots` を毎回 $O(N)$ で再走査し、`133d3`/`133d5`/`133d6` にも個別の型推定ロジックが分散している。また [132c0_mir_egraph.scm](../../src/lir/132c0_mir_egraph.scm) は 64-bit 固定前提で `i32`/`u32` の幅認識簡約を行えていない。

本 Issue では、`L_mir_ssa → L_lir_mach` 降格境界（[132_lir_braun_ssa.scm](../../src/lir/132_lir_braun_ssa.scm) / [c99_lower_abi.scm](../../src/frontends/c99/c99_lower_abi.scm)）で確定スロット型（`mty`）と 32-bit ゼロ拡張保持情報を `frame-objects` メタデータへ一度だけ凍結記録し、下流レジスタ割付・DSE・フレーム圧縮の重複スキャンを段階置換するとともに、`132c0` e-graph を `i32`/`u32` 幅認識簡約へ拡張する。

---

## 2. トレーサビリティ / Traceability
- 前提 Issue: [Issue #1388 (機械型語彙 SSOT 統一 ＆ `L_mir_ssa` Strict Typed スキーマ化)](./1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md)
- 関連資料:
  - [DSN-33-12 パイプライン Pass ＆ Nanopass/Picopass DAG 設計書](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [Issue #1298 (Phase O2: MIR 有界 e-graph ＆ SRA)](./closed/1000-1499/1298-opt-o2-mir-bounded-egraph-c99-sra-and-selective-1cfa.md)
  - [Issue #1301 (Phase O5: Chaitin-Briggs グラフ彩色レジスタ割付)](./closed/1000-1499/1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lir_lang.scm](../../src/lir/lir_lang.scm) / [lir_semantics.scm](../../src/lir/lir_semantics.scm)（`frame-objects` スロット型メタデータ拡張・後方互換フォールバック規定）
- [ ] [132_lir_braun_ssa.scm](../../src/lir/132_lir_braun_ssa.scm) / [132b_c99_mem2reg.scm](../../src/lir/132b_c99_mem2reg.scm) / [c99_lower_abi.scm](../../src/frontends/c99/c99_lower_abi.scm)（降格境界での型付き `frame-objects` 凍結）
- [ ] [133a_lir_window_dse.scm](../../src/lir/133a_lir_window_dse.scm) / [133c1_regalloc_liveness.scm](../../src/lir/133c1_regalloc_liveness.scm) / [133c_lir_regalloc.scm](../../src/lir/133c_lir_regalloc.scm) / [133c2_regalloc_global_callfree.scm](../../src/lir/133c2_regalloc_global_callfree.scm) / [133c2_regalloc_coloring.scm](../../src/lir/133c2_regalloc_coloring.scm) / [134_lir_frame_finalize.scm](../../src/lir/134_lir_frame_finalize.scm)（凍結型メタデータの $O(1)$ 消費 ＆ 重複再スキャン削減）
- [ ] [132c0_mir_egraph.scm](../../src/lir/132c0_mir_egraph.scm)（`i32`/`u32` 幅認識 e-graph 簡約 ＆ 冗長 `%zext`/`%sext` 消去）

---

## 4. 実装方針 / Implementation Plan
<!-- polish-issue フェーズで具体的なメタデータ形式・フォールバック方針・ベンチ計測基準を確定する -->
Target Branch: `feat/1391-mir-to-mach-typed-frame-metadata`

1. （`polish-issue` で詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
<!-- polish-issue フェーズで具体的なコンパイル時間・RSS・生成コード改善基準を確定する -->
- [ ] `133a`〜`134` の重複スロット型スキャンが凍結 `frame-objects` メタデータ消費へ移行し、メタデータ不在入力にも安全にフォールバックすること
- [ ] `test_cpython_tu_budget`・`test_c99_large_tu_budget`・`test_opt_o2`・`test_opt_o5`・`check_scheme_no_diff`（`0 diff`）および Proteus 5 大品質ゲートが 100% PASS すること
