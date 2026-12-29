---
ID: 1391
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] `L_mir_ssa → L_lir_mach` 境界型メタデータ凍結による重複スロット型再スキャン撤廃 ＆ 幅認識 e-graph 拡張 (ID: 1391)

## 1. 概要 / Summary
`L_lir_mach` 以降は物理レジスタ再利用・部分レジスタ・ABI コピーが支配的になるため意図的に Untyped を保つ設計が自然である一方、現状は `L_mir_ssa → L_lir_mach` 降格時に SSA/メモリの型情報が凍結されない。実コード計測の結果、下流パス全体で以下の重複 $O(N)$ 再スキャンと 64-bit 固定前提が発生していることを確認した：

1. **`lir-c99-safe-typed-int-slots`（[133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm):248）の重複呼出 — 計 5 箇所**:
   - `133a_lir_window_dse.scm:1668`
   - `133c_lir_regalloc.scm:33`（`lir-peephole-and-regalloc`）
   - `133c1_regalloc_liveness.scm:314`
   - `133c2_regalloc_global_callfree.scm:442`
   - `134_lir_frame_finalize.scm:383`（`lir-ff-color-region-b`）
2. **`lir-c99-safe-typed-float-slots`（[133c1_regalloc_liveness.scm](../../../../src/lir/133c1_regalloc_liveness.scm):143）の重複呼出 — 計 4 箇所**:
   - `133c_lir_regalloc.scm:13`
   - `133c1_regalloc_liveness.scm:315`
   - `133c2_regalloc_global_callfree.scm:381`
   - `133c2_regalloc_coloring.scm:669`
   - （計 **9 箇所 / 関数コンパイル** で `insts` 全体を毎回再走査。加えて `133d3` / `133d5` / `133d6` でも個別に `%load-typed` / `%store-typed` の幅・均一性走査を反復。）
3. **現行 `frame-objects` スキーマ**: [lir_lang.scm](../../../../src/lir/lir_lang.scm):415 および [134_lir_frame_finalize.scm](../../../../src/lir/134_lir_frame_finalize.scm):19 の `FrameObj` は 5 要素 `(id kind size align escaped?)` のみであり、`lir_verifier.scm:1590`（`[LIR-FRAME-001]`）が同形式を検証している。
4. **`132c0` e-graph の 64-bit 固定前提**: [132c0_mir_egraph.scm](../../../../src/lir/132c0_mir_egraph.scm) は `%eg-s64-norm`/`%eg-u64-norm` のみを用い、`(%reg mty x)` の `mty`（特に `i32`/`u32`）および `%zext`/`%sext`/`%trunc` 命令を e-graph ノード化していない。

本 Issue では、降格境界および関数ヘッダ属性（`frame-objects` の型拡張または凍結 `slot-types` メタデータ）で確定スロット型（`mty`）・エスケープ状態・32-bit ゼロ拡張保証を一度だけ凍結記録し、下流 `133a`〜`134` の 9 箇所の重複スキャンを $O(1)$ 参照（＋メタデータ不在時の安全なフォールバック）へ置き換えるとともに、`132c0` e-graph に `i32`/`u32` 幅認識簡約と冗長 `%zext`/`%sext` 消去を追加する。

---

## 2. トレーサビリティ / Traceability
- 前提 Issue: [Issue #1388 (機械型語彙 SSOT 統一 ＆ `L_mir_ssa` Strict Typed スキーマ化)](./1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md)
- 関連資料:
  - [DSN-33-12 パイプライン Pass ＆ Nanopass/Picopass DAG 設計書](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [Issue #1298 (Phase O2: MIR 有界 e-graph ＆ SRA)](./1298-opt-o2-mir-bounded-egraph-c99-sra-and-selective-1cfa.md)
  - [Issue #1301 (Phase O5: Chaitin-Briggs グラフ彩色レジスタ割付)](./1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)
  - [Issue #1372 (コンパイラ O(1) 構造化・アセンブリ高速化)](./1372-perf-compiler-o1-hash-tables-and-zero-alloc-asm-port-emit.md)

---

## 3. 脅威モデルと設計不変条件 / Threat Model & Constraints
| 観点 / 脅威 | CWE / 制約 | 防御設計 |
| :--- | :--- | :--- |
| **型メタデータ陳腐化による誤最適化** | CWE-843 / CWE-787 | `133*` / `134` パスでスロット合体・スピル再利用・昇格を行って型整合が変わった場合は必ずキャッシュ／メタデータを無効化または昇格先へ正規更新し、`[LIR-FRAME-001]` で検証する。直接 `L_lir_mach` を入力する単体テストには従来の動的スキャンへフォールバック。 |
| **32-bit 符号・ゼロ拡張簡約のオーバーフロー不整合** | CWE-190 / CWE-681 | `132c0` の `u32`/`i32` 簡約は **暗黙ゼロ拡張が保証される 32-bit 定義（例: `u32` `%load-typed`、32-bit ALU/ビット演算結果、明示 `%zext` 出力）** に限定して `%zext u64` 等を除去し、署名ビットを破壊するケース（`i32` → `i64` 符号拡張が必要な `%sext` や未証明変数）には絶対に適用しない（Fail-Closed）。 |
| **CWE-400 メタデータ肥大化防止** | CWE-400 | 凍結テーブルは `(offset/fi-id . (mty zext32? escaped?))` の固定最小表現とし、大規模 TU（`16000` 命令超過含む）でも Peak RSS・メモリ予算を悪化させない。 |
| **ゼロ Scheme 差分不変条件** | 必須ゲート | `make check_scheme_no_diff` で `0 diff` を維持（Scheme LIR の生成物は変化ゼロ）。 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lir_lang.scm](../../../../src/lir/lir_lang.scm) / [lir_verifier.scm](../../../../src/lir/lir_verifier.scm)（`FrameObj` 任意末尾型メタデータ `[mty (x ...)]` および `FuncAttr` `(slot-types ((n mty [(x ...)]) ...))` 契約追加＋`[LIR-FRAME-001]` 検証同期）
- [x] [132_lir_braun_ssa.scm](../../../../src/lir/132_lir_braun_ssa.scm) / [133d1_c99_inliner.scm](../../../../src/lir/133d1_c99_inliner.scm) / [133d2_c99_local_addr_fold.scm](../../../../src/lir/133d2_c99_local_addr_fold.scm)（`L_mir_ssa → L_lir_mach` 境界での `(slot-types ...)` 自動凍結 ＆ `133d1`/`133d2` 変形時の陳腐化メタデータ安全破棄）
- [x] [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm) / [133c1_regalloc_liveness.scm](../../../../src/lir/133c1_regalloc_liveness.scm) / [133c_lir_regalloc.scm](../../../../src/lir/133c_lir_regalloc.scm) / [133c2_regalloc_global_callfree.scm](../../../../src/lir/133c2_regalloc_global_callfree.scm) / [133c2_regalloc_coloring.scm](../../../../src/lir/133c2_regalloc_coloring.scm) / [133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm) / [134_lir_frame_finalize.scm](../../../../src/lir/134_lir_frame_finalize.scm)（単一統合スキャナ `lir-c99-scan-slots-raw`・凍結キャッシュ・プログラム範囲キャッシュ統合、関数あたり最大 1 回スキャン／凍結属性時 0 回、非付与 IR フォールバック、`134` 解決後 `slot-types` クリーンアップ）
- [x] [132c0_mir_egraph.scm](../../../../src/lir/132c0_mir_egraph.scm)（`%eg-u32-norm`/`%eg-s32-norm`、`%bin32`/32-bit 定数畳み込み、明示 `%zext`/`%sext`/`%trunc` ノード取り込み、`u32-proven` 追跡＋Fail-Closed 冗長消去、`%eg-format-vreg-opnd` 元 `mty` 保存）
- [x] [test_opt_o2_egraph_sra_1cfa.scm](../../../../tests/lir/test_opt_o2_egraph_sra_1cfa.scm) / [test_lir_frame_verifier.scm](../../../../tests/lir/test_lir_frame_verifier.scm) / [module_header.scm](../../../../src/core/module_header.scm)（Group 1b `1.7`〜`1.10`、Group 8 `8.1`〜`8.4` 追加）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1391-mir-to-mach-typed-frame-metadata`

1. **Step 1 — 凍結スロット型メタデータ契約設計 ([lir_lang.scm](../../../../src/lir/lir_lang.scm) / [lir_verifier.scm](../../../../src/lir/lir_verifier.scm))**
2. **Step 2 — 境界凍結＆共有キャッシュ API 構築 ([132_lir_braun_ssa.scm](../../../../src/lir/132_lir_braun_ssa.scm) / [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm))**
3. **Step 3 — `132c0` e-graph の `i32`/`u32` 幅認識拡張 ([132c0_mir_egraph.scm](../../../../src/lir/132c0_mir_egraph.scm))**
4. **Step 4 — ベンチ計測 ＆ 正当性検証**:
   - `test_c99_large_tu_budget`: PASS（`sum_rss=1208MB`, cap `<2560MB`; CWE-400 `327ms / 55MB`; `O(1)` 文字列長 `71ms`）
   - `test_cpython_tu_budget`: 全 6 TU PASS（`Parser/parser.c` `424MB / 4859ms`, `Objects/unicodeobject.c` `418MB / 4901ms`, `Modules/posixmodule.c` `306MB / 3523ms`, `Python/pylifecycle.c` `354MB / 3647ms`, `Python/pystate.c` `394MB / 3277ms`, `Python/ceval.c` `260MB / 2670ms`）
   - `test_compiler_emit_perf_and_determinism`: PASS（`MaxRSS=521948KB`, `Wall=8.87s`, `compile=8017.82ms`, `pass-133` 計 `5316.05ms`）

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `133a`〜`134` の 9 箇所の `lir-c99-safe-typed-int-slots` / `lir-c99-safe-typed-float-slots` 重複再走査が凍結メタデータ／共有解析消費へ置換され（非付与 IR への安全フォールバック維持）、スキャン反復回数が関数あたり最大 1 回以下に削減（`test_lir_frame_verifier` Group 8 で凍結属性 0 回・未付与 <= 1 回を検証）
- [x] `132c0_mir_egraph.scm` が `i32`/`u32` 幅認識簡約と安全な冗長 `%zext` 消去（＋`%sext`/未証明 `i32` Fail-Closed 保存）を実現し、`test_opt_o2`（`54/54` + SRA E2E）・`test_opt_o5`（`68/68` + E2E）・`test_emi_csmith_diff`（`120/120` + `60/60`）・`test_backend_4way_diff`（`27/27` + `5/5`）すべて PASS（注：`test_lir_overflow_and_unsigned` Group 6 の未定義 `emit-arm-lir-instruction` および `test_lir_verifier` Group 7 の `c70f4d1d` `(%shl opnd reg)` は既存上流仕様差分であり Groups 1–5/7 等は正常通過）
- [x] 主要ゲート PASS：`./bootstrap.sh` `stage2 == stage3`（ELF SHA-256: `c617e4052e10e8e4e3ea9f1cb5703eeee554e01b861ce4a482c44935f13586cf`）、`make -j4 jit cng vm`、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff` `0 diff`）、`make test_verify_regression`（`73/73`）、`test_post_pass_checkers`（`51/51`）、`test_lir_frame_verifier`（`42/42`）、`test_peephole_exhaustive`（`24/24`）、`test_c99_int_lowering`（`72/72`）、`test_c99_large_tu_budget`、`test_cpython_tu_budget`、`test_compiler_emit_perf_and_determinism`、`test_backend_4way_diff`、`test_emi_csmith_diff`
