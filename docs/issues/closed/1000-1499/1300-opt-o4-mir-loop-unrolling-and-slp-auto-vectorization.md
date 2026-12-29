---
ID: 1300
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] 最適化基盤 Phase O4: MIR SSA 汎用ループ展開（予算制御）＆ 基本ブロック内 SLP 自動ベクトル化（SSE2/NEON） (ID: 1300)

## 1. 概要 / Summary
数値計算・配列処理・コーデック等のホットループ性能を引き上げるため、MIR SSA 層へ **汎用ループ展開** と **基本ブロック内 SLP（Superword-Level Parallelism）自動ベクトル化** を導入した（**最適化基盤 Phase O4**）。

- **MIR 汎用ループ展開（[132c5_mir_loop_unroll.scm](../../../../src/lir/132c5_mir_loop_unroll.scm)）**: [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm) / [132c3_mir_licm.scm](../../../../src/lir/132c3_mir_licm.scm) の自然ループ解析を再利用し、定数トリップカウント完全展開（`trip <= 8`）および `2×`/`4×` 部分展開＋エピローグ端数ループ（MIR SSA `%block` CFG ＆ C99 フラット LIR 共通）を実装。CWE-400 防御として展開係数・ボディ命令数（`<= 32`）・関数あたり追加命令数（`<= 256`）・燃料上限（`512`）および最内ループ限定を強制。
- **基本ブロック内 SLP 自動ベクトル化（[132c7_mir_slp_vec.scm](../../../../src/lir/132c7_mir_slp_vec.scm)）**: 展開後および直線基本ブロック内の同種独立スカラー演算（2×`f64` `addpd`/`subpd`/`mulpd`/`divpd`, 4×`i32` `paddd`/`psubd`/`pxor`/`pand`/`por`, 2×`i64` `paddq`/`psubq`/`pxor`/`pand`/`por`）を検出し、厳格な未整列安全（常に `movupd`）・非エイリアス保証（同一ベース定数非重複オフセットまたは `#1311` PCO `pco-fn-disjoint-base-pairs`）・コストモデル（`vec-cost < scalar-cost`）のもとで 128-bit 型付き LIR ベクトル命令へパック。
- **18 種 128-bit ベクトル命令 ＆ 全 5 バックエンド＋`<lir-vm>` 同期**: [lir_semantics.scm](../../../../src/lir/lir_semantics.scm)（カテゴリ `vector-simd`・`docs/spec_lir.md` 自動生成同期）、[lir_lang.scm](../../../../src/lir/lir_lang.scm)、[lir_verifier.scm](../../../../src/lir/lir_verifier.scm)、[lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)、x86-64 SSE2 ネイティブ命令選択・エンコード（[140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm), [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm), [143c1_x86_peephole_addr_cmp.scm](../../../../src/backends/x86_64/143c1_x86_peephole_addr_cmp.scm), [143d_x86_cfg_liveness.scm](../../../../src/backends/x86_64/143d_x86_cfg_liveness.scm), [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)）、および Portable C / AArch64（デュアル D レジスタ）/ Wasm32 / R7RS Scheme スカラー降格を完備。[verify_backend_opcode_conformance.py](../../../../scripts/verify_backend_opcode_conformance.py) 双方向ラチェット（SSOT 142 命令）も全 5 バックエンド PASS。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-12 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ Axiom 統合設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 前提・連携 Issue:
  - [Issue #1297 (Phase O1: 6 大モノリス Pass の Nanopass / Picopass 分割)](./1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)
  - [Issue #1298 (Phase O2: MIR 有界 e-graph・C99 ローカル SRA・選択的 1-CFA)](./1298-opt-o2-mir-bounded-egraph-c99-sra-and-selective-1cfa.md)
  - [Issue #1294 (IR 検証 Phase V2: MIR/LIR 事後チェッカー＆Axiom 自動検証ブリッジ)](./1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)
  - [Issue #1296 (IR 検証 Phase V4: PCO ＆ IR Mutation DAST)](./1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)
  - [Issue #1311 (PCO 自動シール・コントラクト発行 E2E パイプライン)](./1311-pco-auto-seal-contract-emission-e2e-pipeline.md)
  - [Issue #1312 (IR Mutation DAST MIR SSA 3-way オラクル＆CI 統合)](./1312-ir-mutation-dast-mir-ssa-triple-oracle-and-ci-integration.md)
  - [Issue #1314 (テストビルドディレクトリ分離＆並列検証高速化)](./1314-isolated-test-build-dirs-and-parallel-verification-speedup.md)
  - [Issue #1320 (コンパイラ衛生・PEG ReDoS Self-SAST ルールパック)](./1320-compiler-hygiene-and-peg-redos-sast-rule-pack.md)
- 後続 Issue:
  - [Issue #1301 (Phase O5: Graph Coloring・DAG 命令スケジューリング＆宣言的 Peephole)](../../1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規モジュール・テスト
- [x] [132c5_mir_loop_unroll.scm](../../../../src/lir/132c5_mir_loop_unroll.scm)（予算制御付き汎用ループ展開 Nanopass）
- [x] [132c7_mir_slp_vec.scm](../../../../src/lir/132c7_mir_slp_vec.scm)（基本ブロック内 SLP 自動ベクトル化）
- [x] [test_opt_o4_unroll_slp.scm](../../../../tests/lir/test_opt_o4_unroll_slp.scm)（47 単体テスト: MIR SSA 展開＋`#1294` 検証＋CWE-400＋SLP 負例＋全 18 命令 5 バックエンド＆`<lir-vm>`）
- [x] [test_c99_opt_o4_unroll_slp_e2e.sh](../../../../tests/c99/test_c99_opt_o4_unroll_slp_e2e.sh)（GCC `-O0`/`-O2` 差動・未整列 `+3B`・エイリアス負例・IEEE 754 `-0.0`/`NaN`/`Inf`・Portable C・速度向上ベンチマーク）

### 更新ファイル
- [x] [lir_semantics.scm](../../../../src/lir/lir_semantics.scm), [lir_lang.scm](../../../../src/lir/lir_lang.scm), [lir_verifier.scm](../../../../src/lir/lir_verifier.scm), [spec_lir.md](../../../spec_lir.md), [generate_spec_lir.scm](../../../../scripts/generate_spec_lir.scm)
- [x] [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm), [132_lir_braun_ssa.scm](../../../../src/lir/132_lir_braun_ssa.scm), [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm), [133b_lir_liveness_forward.scm](../../../../src/lir/133b_lir_liveness_forward.scm), [133c1_regalloc_liveness.scm](../../../../src/lir/133c1_regalloc_liveness.scm), [134_lir_frame_finalize.scm](../../../../src/lir/134_lir_frame_finalize.scm)
- [x] [lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)（32 スロット `xmm-bs`・18 ベクトル命令・`%proof-seal` `:bounds-checked` マーカー対応）
- [x] [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm), [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm), [143c1_x86_peephole_addr_cmp.scm](../../../../src/backends/x86_64/143c1_x86_peephole_addr_cmp.scm), [143d_x86_cfg_liveness.scm](../../../../src/backends/x86_64/143d_x86_cfg_liveness.scm), [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)
- [x] [150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm)（デュアル D レジスタ 18 命令・大オフセット対応・既存 `%tmp2`/`%hp` `x19` 競合＆ローカル `%direct-jump` `x10` 破壊修正）
- [x] [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm), [160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm), [170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm), [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm), [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm), [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm)
- [x] [proof_verifier.scm](../../../../src/axiom/proof_verifier.scm)（エピローグ callee-saved 復元除外による PCO `restrict` 伝播改善）, [120b_stack_promotion.scm](../../../../src/frontends/scheme/120b_stack_promotion.scm)（TBAA 変数シャドーイング修正）, [132c0_mir_egraph.scm](../../../../src/lir/132c0_mir_egraph.scm)（Self-SAST 0 違反化）, [c99_lower_inline_asm.scm](../../../../src/frontends/c99/c99_lower_inline_asm.scm)（レガシー `cons` メタ互換性修正）
- [x] [pass_manager.scm](../../../../src/core/pass_manager.scm), [module_header.scm](../../../../src/core/module_header.scm), [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm), [sources.mk](../../../../mk/sources.mk), [test_compiler.mk](../../../../mk/test_compiler.mk), [Makefile](../../../../Makefile)
- [x] [test_backend_opcode_conformance.scm](../../../../tests/backend/test_backend_opcode_conformance.scm), [test_backend_4way_diff_emit.scm](../../../../tests/backend/test_backend_4way_diff_emit.scm)（`c99_opt_o4_slp_unroll`・`poly_vec_128_o4` 追加）

---

## 4. セキュリティ・正確性脅威分析 / Security & Correctness Threat Analysis (CWE)

| CWE / リスク | 脅威ベクトル | 実装済み対策（Fail-Closed） |
|---|---|---|
| **CWE-400**（コード膨張・コンパイル時間爆発） | ネストループの乗算的展開、巨大ボディ展開による I-cache 圧迫・RSS 爆発 | 展開係数上限（`2` / `4`、定数小ループのみ `<= 8`）、ボディ命令数上限（`<= 32`）、関数あたり展開追加上限（`<= 256`）、最内ループ限定、燃料上限 `512`（`SAST-SELFHOST-008-FUEL` 準拠） |
| **CWE-119 / CWE-125 / CWE-787**（未整列フォールト・エイリアス誤ベクトル化） | 非 16-byte 整列ポインタへの `movapd`/`movdqa` による `#GP` クラッシュ、重複・エイリアス可能性のあるメモリ load/store の並列パック | 常に未整列命令 **`movupd` / `movdqu`** のみ発行（`movapd`/`movdqa` 発行ゼロをテストで強制）。メモリ依存は同一ベース定数非重複オフセットまたは `#1311` PCO `pco-fn-disjoint-base-pairs` 証明必須、未証明時は Fail-Closed スキップ。偽造 `%proof-seal`（CWE-807）は Fail-Closed 拒否 |
| **IEEE 754 浮動小数点厳密性** | `NaN` / `-0.0` / 丸め順序がスカラーと乖離し 5-way 差動不一致を起こす | レーン独立・同種演算（`2×f64`, `4×i32`, `2×i64`）のみパックし非安全な FP 再結合を禁止。`-0.0`/`NaN`/`Inf` で GCC `-O0`/`-O2` とビット完全一致 |
| **ABI / GC セーフポイント整合性** | XMM ベクトル仮想レジスタが `%safepoint-poll` を跨ぎスタックマップ欠落を引き起こす | `%safepoint-poll` / 関数呼出 / `%inline-asm` / アトミック命令を含むブロックは SLP 対象外（Fail-Closed） |

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] 汎用ループ展開 ＋ SLP 自動ベクトル化により対象数値/配列カーネル（`daxpy` / ベクトル加算・XOR 等）の実行速度向上が実測されること
- [x] `make test_backend_opcode_conformance`、`make test_backend_4way_diff`、`make test_emi_csmith_diff`、`make test_ir_mutation_dast_smoke`、`make test_ir_verify_parallel` が未整列・エイリアス境界負例を含め PASS すること
- [x] `make test_c99_large_tu_budget` および `make test_cpython_tu_budget` が PASS し、コード膨張・RSS 退行が予算内に収まること
- [x] `make verify_module_headers`、`make verify_wasm_stubs_parity`、`make lint_sexpr`、`make test_self_sast` が PASS すること
- [x] `make check_scheme_no_diff`（0 diff）および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること

---

## 6. 検証結果サマリー / Verification Summary (2026-12-29)
- **実測速度向上（`make test_opt_o4` / `o4_bench.c`, `N=4096, REPS=4000`, `-O2` ベースライン比較・全チェックサム一致）**:
  - `bench_daxpy` (`2×f64` SSE2 `mulpd`/`addpd`): **`27.09–27.81 ms → 13.30–16.65 ms`（`1.67×–2.08×` 高速化）**
  - `bench_add_i32` (`4×i32` SSE2 `paddd`): **`19.34–21.62 ms → 3.61–3.77 ms`（`5.36×–5.73×` 高速化）**
  - `bench_xor_u64` (`2×u64` SSE2 `pxor`): **`12.25–14.30 ms → 7.58–7.91 ms`（`1.55×–1.85×` 高速化）**
- **単体・差動・ファズ・予算ゲート**:
  - `make test_opt_o4`: **47/47 単体 PASS**＋C99 E2E（GCC `-O0`/`-O2`・未整列 `+3B`・エイリアス負例・IEEE 754・Portable C・ベンチマーク）**PASS**
  - `make test_backend_opcode_conformance`: **SSOT 142 命令**・全 5 バックエンド（`x86_64` 135, `c` 131, `wasm` 123, `aarch64` 131, `scheme` 131）＋ 3/3 負例ラチェット **PASS**
  - `make test_backend_4way_diff`: **26/26 ケース × 6 実行環境 = 156 実行**（新規 `c99_opt_o4_slp_unroll`・`poly_vec_128_o4` 含む `<lir-vm>` / x86-64 / C GCC UBSan / C Clang UBSan / AArch64 QEMU / R7RS Scheme）**100% 一致 PASS**
  - `make test_ir_mutation_dast_smoke`: **179/179 + 3重 LIR/MIR オラクル PASS**
  - `make test_emi_csmith_diff`: **60/60 EMI + 120/120 UB-free C99 差動 PASS**
  - `make test_ir_verify_parallel`: **全 22 並列ゲート PASS**（`self_sast` **0 違反**, `test_self_sast` **169/169**, `test_self_dast_smoke` PASS）
  - `make test_c99_large_tu_budget` & `make test_cpython_tu_budget`: **PASS**
  - `make test_opt_o2` & `make test_opt_o3` (**50/50 + FBIP/Region E2E**): **PASS**
- **Proteus 5 Quality Gates**:
  - Gate 1–3: `verify_zero_gauche` / `lint_sexpr` (`747` files) / `test_lint_sexpr` (`29/29`) / `verify_module_headers` (`0 errors`) / `test_verify_module_headers` (`17/17`) / `verify_wasm_stubs_parity` / `test_r7rs_traceability` (`100%`) / `check_scheme_no_diff` (`0 diff`) / `verify_md_links` (`0 errors`) / `pre-commit` **全 PASS**
  - Gate 4: `./bootstrap.sh` 全 14 モジュール＋`proteus_kernel_stdlib`＋最終 ELF **`stage2 == stage3` ビット完全一致**（SHA-256: `75233fa60cac218753d07327d67c5d057b1acdf5dc868d0d271a70e5a28778c8`, `verify_public_claims.py --sync` 同期済み）
  - Gate 5: `make -j4 jit cng vm proteus-cc` / `make test_fast`（12/12 C99 E2E シャード含む全 PASS）/ `make test_verify_regression` / `test_sh_c99_floating_point` (`17/17`) / `test_sh_sse2_xmm_abi` (`9/9`, 47/47 SSE2 GNU `as` バイト一致) / `test_sh_c99_e2e` (`14/14`) **全 PASS**
