---
ID: 1297
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] 最適化基盤 Phase O1: 6 大モノリス Pass の Nanopass / Picopass / Femtopass 物理分割・Pass 依存 DAG 厳格化（ゼロ挙動変更） (ID: 1297)

## 1. 概要 / Summary
[DSN-33-12](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md) が定める 4 階層アーキテクチャ（`Pipeline` / `Pass` / `Nanopass` / `Picopass`＋`femto`/`atto` 分離）を徹底するため、現在モノリス化している **6 大 Pass 群** を責務単位へ物理分割し、Pass 依存 DAG メタデータを厳格化する（**最適化基盤 Phase O1、ゼロ挙動変更リファクタリング**）。

1. [050_cp0.scm](../../src/frontends/scheme/050_cp0.scm)（2,590 行）→ `048_inline.scm`（β簡約・インライン） / `049_loop_fusion.scm`（融合規則群 `define-picopass` 化） / 純粋 `050_cp0.scm`（`fuse-rules` のみ）
2. [080_annotator.scm](../../src/frontends/scheme/080_annotator.scm)（1,887 行）＋ [090_rtyper.scm](../../src/frontends/scheme/090_rtyper.scm)（1,339 行）→ `080a_absint_types.scm`（`femto`） / `080b_cfa_monomorph.scm` / `090a_rtyper_unbox.scm` / `090b_tail_unroll.scm`
3. [120_alias_escape.scm](../../src/frontends/scheme/120_alias_escape.scm)（738 行）→ `120a_escape_analysis.scm`（`femto`） / `120b_stack_promotion.scm`（`pico`） / `121_sra.scm`（`pico`）
4. [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)（1,928 行）→ `132c1_mir_sccp.scm` / `132c2_mir_gvn.scm` / `132c3_mir_licm.scm` / `132c4_mir_loop_unswitch_bce.scm` / `132c6_mir_adce.scm`
5. [128_lir_branch_fusion.scm](../../src/lir/128_lir_branch_fusion.scm)（1,043 行）＋ [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm)（2,528 行）→ `128a_branch_fusion.scm`（`pico`） / `128b_hot_cold_split.scm`（独立 Pass）、および `133d` の 5 サブパス個別ファイル化
6. [133c_lir_regalloc.scm](../../src/lir/133c_lir_regalloc.scm)（2,916 行）＋ [143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm)（4,792 行）→ 生存区間/干渉解析（`femto`）・割付器コア・書き換え/窓規則（`pico` + `fuse-window-rules`）への分離

あわせて [pass_manager.scm](../../src/core/pass_manager.scm) の `:requires` / `:preserves` / `:invalidates` を厳格化し、ルール単位 Auto-Bisect（`DSN-33-12 §7.3`）および [Issue #1294](./closed/1000-1499/1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md) の Axiom 実パス検証ブリッジを差し込める土台を整える。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-12 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 関連 Issue:
  - [Issue #1294 (IR 検証 Phase V2: MIR/LIR 事後チェッカー＆Axiom 自動検証ブリッジ)](./closed/1000-1499/1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)
- 後続 Issue:
  - [Issue #1298 (Phase O2: MIR 有界 e-graph・C99 ローカル SRA・選択的 1-CFA)](./1298-opt-o2-mir-bounded-egraph-c99-sra-and-selective-1cfa.md)
  - [Issue #1299 (Phase O3: 静的一意性解析・GC 互換限定 FBIP・スコープリージョン推論)](./1299-opt-o3-static-uniqueness-fbip-and-region-inference.md)
  - [Issue #1300 (Phase O4: MIR 汎用ループ展開＆SLP 自動ベクトル化)](./1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)
  - [Issue #1301 (Phase O5: Graph Coloring・DAG 命令スケジューリング＆宣言的 Peephole)](./1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [pass_manager.scm](../../src/core/pass_manager.scm)
- [ ] [sources.mk](../../mk/sources.mk)
- [ ] [050_cp0.scm](../../src/frontends/scheme/050_cp0.scm)
- [ ] [080_annotator.scm](../../src/frontends/scheme/080_annotator.scm)
- [ ] [090_rtyper.scm](../../src/frontends/scheme/090_rtyper.scm)
- [ ] [120_alias_escape.scm](../../src/frontends/scheme/120_alias_escape.scm)
- [ ] [128_lir_branch_fusion.scm](../../src/lir/128_lir_branch_fusion.scm)
- [ ] [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)
- [ ] [133c_lir_regalloc.scm](../../src/lir/133c_lir_regalloc.scm)
- [ ] [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm)
- [ ] [143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1297-opt-o1-nanopass-picopass-decomposition`

> （`polish-issue` フェーズで詳細化予定）

1. 各モノリスを「解析（`femto`）→ 変換コア（単一責務 Nanopass / グラフ Pass）→ 局所書き換え（`pico` + `fuse-rules` / `fuse-window-rules`）」へ段階的に分割し、各段階でゼロ挙動変更（`check_scheme_no_diff` 0 diff）を維持する。
2. [sources.mk](../../mk/sources.mk) のロード順序および `WASM_CC_SRCS` 等の既存分離境界を崩さず新規モジュールを配線する。
3. [pass_manager.scm](../../src/core/pass_manager.scm) の `:requires` / `:preserves` / `:invalidates` メタデータを全分割パスで完全記述し、DAG 整合性・Auto-Bisect 動作を検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 上記 6 大モノリス Pass が単一責務 Nanopass / `define-picopass` / `define-femtopass` 構成へ分割されること
- [ ] `mk/sources.mk` と `pass_manager.scm` の依存 DAG メタデータが整合し、Auto-Bisect 検証が PASS すること
- [ ] `make check_scheme_no_diff`（0 diff）、`make lint_sexpr`、`make test_nanopass`、`test_c99_large_tu_budget`、および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
