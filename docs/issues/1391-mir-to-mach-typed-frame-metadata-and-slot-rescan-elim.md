---
ID: 1391
種別: Feature
優先度: High
ステータス: Open (In Progress)
---

# [FEAT/ENH] `L_mir_ssa → L_lir_mach` 境界型メタデータ凍結による重複スロット型再スキャン撤廃 ＆ 幅認識 e-graph 拡張 (ID: 1391)

## 1. 概要 / Summary
`L_lir_mach` 以降は物理レジスタ再利用・部分レジスタ・ABI コピーが支配的になるため意図的に Untyped を保つ設計が自然である一方、現状は `L_mir_ssa → L_lir_mach` 降格時に SSA/メモリの型情報が凍結されない。実コード計測の結果、下流パス全体で以下の重複 $O(N)$ 再スキャンと 64-bit 固定前提が発生していることを確認した：

1. **`lir-c99-safe-typed-int-slots`（[133a_lir_window_dse.scm](../../src/lir/133a_lir_window_dse.scm):248）の重複呼出 — 計 5 箇所**:
   - `133a_lir_window_dse.scm:1668`
   - `133c_lir_regalloc.scm:33`（`lir-peephole-and-regalloc`）
   - `133c1_regalloc_liveness.scm:314`
   - `133c2_regalloc_global_callfree.scm:442`
   - `134_lir_frame_finalize.scm:383`（`lir-ff-color-region-b`）
2. **`lir-c99-safe-typed-float-slots`（[133c1_regalloc_liveness.scm](../../src/lir/133c1_regalloc_liveness.scm):143）の重複呼出 — 計 4 箇所**:
   - `133c_lir_regalloc.scm:13`
   - `133c1_regalloc_liveness.scm:315`
   - `133c2_regalloc_global_callfree.scm:381`
   - `133c2_regalloc_coloring.scm:669`
   - （計 **9 箇所 / 関数コンパイル** で `insts` 全体を毎回再走査。加えて `133d3` / `133d5` / `133d6` でも個別に `%load-typed` / `%store-typed` の幅・均一性走査を反復。）
3. **現行 `frame-objects` スキーマ**: [lir_lang.scm](../../src/lir/lir_lang.scm):415 および [134_lir_frame_finalize.scm](../../src/lir/134_lir_frame_finalize.scm):19 の `FrameObj` は 5 要素 `(id kind size align escaped?)` のみであり、`lir_verifier.scm:1590`（`[LIR-FRAME-001]`）が同形式を検証している。
4. **`132c0` e-graph の 64-bit 固定前提**: [132c0_mir_egraph.scm](../../src/lir/132c0_mir_egraph.scm) は `%eg-s64-norm`/`%eg-u64-norm` のみを用い、`(%reg mty x)` の `mty`（特に `i32`/`u32`）および `%zext`/`%sext`/`%trunc` 命令を e-graph ノード化していない。

本 Issue では、降格境界および関数ヘッダ属性（`frame-objects` の型拡張または凍結 `slot-types` メタデータ）で確定スロット型（`mty`）・エスケープ状態・32-bit ゼロ拡張保証を一度だけ凍結記録し、下流 `133a`〜`134` の 9 箇所の重複スキャンを $O(1)$ 参照（＋メタデータ不在時の安全なフォールバック）へ置き換えるとともに、`132c0` e-graph に `i32`/`u32` 幅認識簡約と冗長 `%zext`/`%sext` 消去を追加する。

---

## 2. トレーサビリティ / Traceability
- 前提 Issue: [Issue #1388 (機械型語彙 SSOT 統一 ＆ `L_mir_ssa` Strict Typed スキーマ化)](./closed/1000-1499/1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md)
- 関連資料:
  - [DSN-33-12 パイプライン Pass ＆ Nanopass/Picopass DAG 設計書](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [Issue #1298 (Phase O2: MIR 有界 e-graph ＆ SRA)](./closed/1000-1499/1298-opt-o2-mir-bounded-egraph-c99-sra-and-selective-1cfa.md)
  - [Issue #1301 (Phase O5: Chaitin-Briggs グラフ彩色レジスタ割付)](./closed/1000-1499/1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)
  - [Issue #1372 (コンパイラ O(1) 構造化・アセンブリ高速化)](./closed/1000-1499/1372-perf-compiler-o1-hash-tables-and-zero-alloc-asm-port-emit.md)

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
- [ ] [lir_lang.scm](../../src/lir/lir_lang.scm) / [lir_verifier.scm](../../src/lir/lir_verifier.scm)（`FrameObj` 任意末尾型メタデータ `[mty flags]` または `FuncAttr` としての凍結スロット型契約および `[LIR-FRAME-001]` 検証同期）
- [ ] [c99_lower_abi.scm](../../src/frontends/c99/c99_lower_abi.scm) / [132_lir_braun_ssa.scm](../../src/lir/132_lir_braun_ssa.scm) / [132b_c99_mem2reg.scm](../../src/lir/132b_c99_mem2reg.scm)（降格・昇格境界での凍結スロット型テーブル生成＋`%reg` ラッパ/オフセット対応付け）
- [ ] [133a_lir_window_dse.scm](../../src/lir/133a_lir_window_dse.scm) / [133c1_regalloc_liveness.scm](../../src/lir/133c1_regalloc_liveness.scm) / [133c_lir_regalloc.scm](../../src/lir/133c_lir_regalloc.scm) / [133c2_regalloc_global_callfree.scm](../../src/lir/133c2_regalloc_global_callfree.scm) / [133c2_regalloc_coloring.scm](../../src/lir/133c2_regalloc_coloring.scm) / [134_lir_frame_finalize.scm](../../src/lir/134_lir_frame_finalize.scm)（9 箇所の `lir-c99-safe-typed-*` 呼び出しを共有凍結テーブル・ハッシュ参照へ統合）
- [ ] [133d3_c99_diamond_join.scm](../../src/lir/133d3_c99_diamond_join.scm) / [133d5_c99_ebb_cse.scm](../../src/lir/133d5_c99_ebb_cse.scm) / [133d6_c99_entry_dedup.scm](../../src/lir/133d6_c99_entry_dedup.scm)（安全に共有可能な箇所での凍結スロット情報再利用・一貫性確保）
- [ ] [132c0_mir_egraph.scm](../../src/lir/132c0_mir_egraph.scm)（`i32`/`u32` 幅認識定数正規化・明示 `%zext`/`%sext`/`%trunc` ノード取り込み・安全簡約ルール追加）
- [ ] [test_opt_o2_egraph_sra_1cfa.scm](../../tests/lir/test_opt_o2_egraph_sra_1cfa.scm) / [test_lir_frame_verifier.scm](../../tests/lir/test_lir_frame_verifier.scm)（幅認識 e-graph 簡約と凍結スロットメタデータ検証テスト追加）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1391-mir-to-mach-typed-frame-metadata`

1. **Step 1 — 凍結スロット型メタデータ契約設計 ([lir_lang.scm](../../src/lir/lir_lang.scm) / [lir_verifier.scm](../../src/lir/lir_verifier.scm))**:
   - `FrameObj`（または関数属性 `(slot-types ...)` / 拡張 `(id kind size align escaped? [mty flags])`）として、既存 5 要素 `frame-objects` と後方互換なスロット型・32-bit ゼロ拡張保証表現を設計し、[134_lir_frame_finalize.scm](../../src/lir/134_lir_frame_finalize.scm) の `lir-ff-replace-clauses` でフレーム確定時に安全に破棄または `frame-layout` へ引き継ぐ。
   - [lir_verifier.scm](../../src/lir/lir_verifier.scm) の `[LIR-FRAME-001]` チェッカーで不正型メタデータを拒否する。
2. **Step 2 — 境界凍結＆共有キャッシュ API 構築 ([c99_lower_abi.scm](../../src/frontends/c99/c99_lower_abi.scm) / [132_lir_braun_ssa.scm](../../src/lir/132_lir_braun_ssa.scm) / [133a_lir_window_dse.scm](../../src/lir/133a_lir_window_dse.scm))**:
   - `L_mir_ssa → L_lir_mach` 境界（および関数単位エントリ `133a`/`133c`）で各非エスケープスタックスロットの `safe-int-slots`（`w32`/`w16`/`w8`）・`safe-float-slots`（`f32`/`f64`）・`escaped-ivs` を **1 回のみ計算または `frame-objects` から直接投影**し、`fn-ctx`／関数属性として下流へ伝播。
   - 共有アクセス API（例：`lir-fn-frozen-slot-types`）を `133a`, `133c`, `133c1`, `133c2_global`, `133c2_coloring`, `134` の全 9 呼出サイトで消費し、フレーム変更を伴う箇所では一貫して無効化・再構築、かつ属性非付与 IR に対しては従来スキャンへ無条件フォールバックする。
3. **Step 3 — `132c0` e-graph の `i32`/`u32` 幅認識拡張 ([132c0_mir_egraph.scm](../../src/lir/132c0_mir_egraph.scm))**:
   - e-node に表現幅タグ（`'w32u`, `'w32s`, `'w64`）を付与するか、型別正規化ヘルパ `%eg-u32-norm` / `%eg-s32-norm` を導入し、`u32`/`i32` 演算の 32-bit 剰余畳み込み（`+`/`-`/`*`/`and`/`or`/`xor`/シフト `& 31`）を 64-bit 演算と誤同値化させずに飽和させる。
   - 単項命令 `%zext` / `%sext` / `%trunc` を e-graph に登録し、安全性が証明された範囲でのみ以下の等価性ルールを追加：
     - `(%trunc i32 (%zext i64 x_u32))` ⇔ `x_u32`
     - `(%zext u64 x_proven_u32)` ⇔ `x_proven_u32`（`x_proven_u32` が `(%load-typed u32 ...)` または 32-bit ゼロ拡張定義のときのみ）
     - `(%bit-and x_u32 4294967295)` ⇔ `x_u32`（同上条件付き）
   - [132c0_mir_egraph.scm](../../src/lir/132c0_mir_egraph.scm) 抽出時の `%eg-format-vreg-opnd` が元の `mty` を厳格に保存することを確認。
4. **Step 4 — ベンチ計測 ＆ 正当性検証**:
   - [test_opt_o2_egraph_sra_1cfa.scm](../../tests/lir/test_opt_o2_egraph_sra_1cfa.scm) に `u32`/`i32` 幅認識飽和・冗長 `%zext` 消去の正例および負例（`i32` 負値に対する `%sext` を誤消去しない保証）を追加。
   - [test_lir_frame_verifier.scm](../../tests/lir/test_lir_frame_verifier.scm) に凍結 `frame-objects` スロット型チェックとフォールバックテストを追加。
   - `test_cpython_tu_budget`・`test_c99_large_tu_budget`・`test_compiler_emit_perf_and_determinism` で再スキャン削減によるコンパイル時間・RSS 改善を計測記録する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] `133a`〜`134` の 9 箇所の `lir-c99-safe-typed-int-slots` / `lir-c99-safe-typed-float-slots` 重複再走査が凍結メタデータ／共有解析消費へ置換され（非付与 IR への安全フォールバック維持）、スキャン反復回数が関数あたり最大 1 回以下に削減されること
- [ ] `132c0_mir_egraph.scm` が `i32`/`u32` 幅認識簡約と安全な冗長 `%zext` 消去を実現し、`test_opt_o2`・`test_emi_csmith_diff`・`test_lir_overflow_and_unsigned` に 100% 適合すること
- [ ] 以下全ゲート PASS（`check_scheme_no_diff` `0 diff`・3 段階ブートストラップ含む）：
  - `make lint_sexpr verify_zero_gauche check_scheme_no_diff`
  - `make test_opt_o2 test_opt_o5 test_lir_frame_verifier test_peephole_exhaustive test_c99_int_lowering test_lir_overflow_and_unsigned`
  - `make test_c99_large_tu_budget test_cpython_tu_budget test_compiler_emit_perf_and_determinism test_backend_4way_diff test_emi_csmith_diff`
  - `SKIP_STATIC_GATES=1 make test_fast && make test_verify_regression && ./bootstrap.sh && make -j4 jit cng vm`
