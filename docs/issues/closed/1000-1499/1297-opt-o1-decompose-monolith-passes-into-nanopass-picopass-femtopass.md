---
ID: 1297
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] 最適化基盤 Phase O1: 6 大モノリス Pass の Nanopass / Picopass / Femtopass 物理分割・Pass 依存 DAG 厳格化（ゼロ挙動変更） (ID: 1297)

## 1. 概要 / Summary
[DSN-33-12](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md) が定める 4 階層アーキテクチャ（`Pipeline` / `Pass` / `Nanopass` / `Picopass`＋`femto`/`atto` 分離）を徹底するため、モノリス化していた **6 大 Pass 群** を責務単位へ物理分割（計 `39` ファイル / `21,058` 行）し、[pass_manager.scm](../../../../src/core/pass_manager.scm) の Pass 依存 DAG メタデータ（`:requires` / `:preserves` / `:invalidates`）と検証 API を厳格化した（**最適化基盤 Phase O1、ゼロ挙動変更リファクタリング**）。

### 物理分割結果（実測行数）

| # | 分割元モノリス（旧行数） | 分割後モジュール構成（実測行数） | 追加された宣言的規則 |
|---|---|---|---|
| 1 | `050_cp0.scm` (`2,590`) | [048_inline.scm](../../../../src/frontends/scheme/048_inline.scm) (`757`) / [049_loop_fusion.scm](../../../../src/frontends/scheme/049_loop_fusion.scm) (`832`) / [050_cp0.scm](../../../../src/frontends/scheme/050_cp0.scm) (`1,060`) | `define-picopass` 5 規則（`rule-fusion-map-map`, `rule-fusion-map-filter`, `rule-fusion-fold-map`, `rule-fusion-fold-iota`, `rule-fusion-stream-map-map`） |
| 2 | `080_annotator.scm` (`1,887`) + `090_rtyper.scm` (`1,343`) | [080a_absint_types.scm](../../../../src/frontends/scheme/080a_absint_types.scm) (`720`) / [080b_cfa_monomorph.scm](../../../../src/frontends/scheme/080b_cfa_monomorph.scm) (`1,193`) / [080_annotator.scm](../../../../src/frontends/scheme/080_annotator.scm) (`18`) / [090a_rtyper_unbox.scm](../../../../src/frontends/scheme/090a_rtyper_unbox.scm) (`847`) / [090b_tail_unroll.scm](../../../../src/frontends/scheme/090b_tail_unroll.scm) (`440`) / [090_rtyper.scm](../../../../src/frontends/scheme/090_rtyper.scm) (`72`) | `define-femtopass` 1 規則（`femto-absint-const-type`） |
| 3 | `120_alias_escape.scm` (`738`) | [120a_escape_analysis.scm](../../../../src/frontends/scheme/120a_escape_analysis.scm) (`317`) / [120b_stack_promotion.scm](../../../../src/frontends/scheme/120b_stack_promotion.scm) (`153`) / [120_alias_escape.scm](../../../../src/frontends/scheme/120_alias_escape.scm) (`30`) / [121_sra.scm](../../../../src/frontends/scheme/121_sra.scm) (`307`) | `femto-escape-alloc-kind`, `rule-escape-stack-promote-cons`, `rule-sra-pair-proj` |
| 4 | `132c_mir_ssa_opts.scm` (`2,533`) | [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm) (`587`) / [132c1_mir_sccp.scm](../../../../src/lir/132c1_mir_sccp.scm) (`389`) / [132c2_mir_gvn.scm](../../../../src/lir/132c2_mir_gvn.scm) (`225`) / [132c3_mir_licm.scm](../../../../src/lir/132c3_mir_licm.scm) (`409`) / [132c4_mir_loop_unswitch_bce.scm](../../../../src/lir/132c4_mir_loop_unswitch_bce.scm) (`754`) / [132c6_mir_adce.scm](../../../../src/lir/132c6_mir_adce.scm) (`194`) | 番号予約（`132c0` O2 e-graph / `132c5` O4 unroll / `132c7` O4 SLP） |
| 5 | `128_lir_branch_fusion.scm` (`1,043`) + `133d_lir_c99_opt.scm` (`2,794`) | [128a_branch_fusion.scm](../../../../src/lir/128a_branch_fusion.scm) (`773`) / [128b_hot_cold_split.scm](../../../../src/lir/128b_hot_cold_split.scm) (`272`) / [128_lir_branch_fusion.scm](../../../../src/lir/128_lir_branch_fusion.scm) (`13`) / [133d1_c99_inliner.scm](../../../../src/lir/133d1_c99_inliner.scm) (`772`) / [133d2_c99_local_addr_fold.scm](../../../../src/lir/133d2_c99_local_addr_fold.scm) (`512`) / [133d3_c99_diamond_join.scm](../../../../src/lir/133d3_c99_diamond_join.scm) (`410`) / [133d4_c99_pco.scm](../../../../src/lir/133d4_c99_pco.scm) (`186`) / [133d5_c99_ebb_cse.scm](../../../../src/lir/133d5_c99_ebb_cse.scm) (`361`) / [133d6_c99_entry_dedup.scm](../../../../src/lir/133d6_c99_entry_dedup.scm) (`584`) / [133d_lir_c99_opt.scm](../../../../src/lir/133d_lir_c99_opt.scm) (`10`) | 既存 `rule-lir-fuse-*`・`*proof-seal-cap*` 消費経路維持 |
| 6 | `133c_lir_regalloc.scm` (`2,916`) + `143c_x86_peephole_reg_mem.scm` (`4,836`) | [133c1_regalloc_liveness.scm](../../../../src/lir/133c1_regalloc_liveness.scm) (`931`) / [133c2_regalloc_global_callfree.scm](../../../../src/lir/133c2_regalloc_global_callfree.scm) (`768`) / [133c3_regalloc_folds.scm](../../../../src/lir/133c3_regalloc_folds.scm) (`717`) / [133c_lir_regalloc.scm](../../../../src/lir/133c_lir_regalloc.scm) (`552`) / [143c1_x86_peephole_addr_cmp.scm](../../../../src/backends/x86_64/143c1_x86_peephole_addr_cmp.scm) (`1,644`) / [143c2_x86_peephole_spill_fwd.scm](../../../../src/backends/x86_64/143c2_x86_peephole_spill_fwd.scm) (`722`) / [143c3_x86_peephole_callee_saved.scm](../../../../src/backends/x86_64/143c3_x86_peephole_callee_saved.scm) (`962`) / [143c4_x86_peephole_mov_zext.scm](../../../../src/backends/x86_64/143c4_x86_peephole_mov_zext.scm) (`890`) / [143c5_x86_peephole_shift_fold.scm](../../../../src/backends/x86_64/143c5_x86_peephole_shift_fold.scm) (`666`) / [143c_x86_peephole_reg_mem.scm](../../../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) (`9`) | `femto-lir-reg-def-use-mask`, `rule-lir-regalloc-self-mov`, `rule-x86-regmem-self-copy-test`, `rule-x86-regmem-redundant-zext32` |

> [!NOTE]
> インタプリタ実行時（`gosh build/compiler.scm`）に新規トップレベル `define-picopass` / `define-femtopass` マクロ展開が `*symbol-counter*` を進めて `__inl_v_NNNN` ラベル番号をずらさないよう、新規ルールブロック前後で `*symbol-counter*` を保存・復元している（AOT コンパイル時はビルド時展開のため no-op）。これにより未変更ベースライン `74d5da6` に対して **完全 0 diff** を維持している。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-12 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 完了済み前提・連携基盤:
  - [Issue #1294 (IR 検証 Phase V2: MIR/LIR 事後チェッカー＆Axiom 自動検証ブリッジ)](./1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)
  - [Issue #1295 (IR 検証 Phase V3: HIR 盲点の解消＆C99 sema 型付き AST / Self-SAST 監査)](./1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)
  - [Issue #1310 (モジュールヘッダエクスポート静的検査＆SSOT 一本化)](./1310-static-module-header-export-checker-and-ssot-unification.md)
  - [Issue #1311 (PCO 自動シール・コントラクト発行 E2E パイプライン)](./1311-pco-auto-seal-contract-emission-e2e-pipeline.md)
  - [Issue #1312 (IR Mutation DAST MIR SSA 3-way オラクル＆CI 統合)](./1312-ir-mutation-dast-mir-ssa-triple-oracle-and-ci-integration.md)
  - [Issue #1314 (テストビルドディレクトリ分離＆並列検証高速化)](./1314-isolated-test-build-dirs-and-parallel-verification-speedup.md)
  - [Issue #1320 (コンパイラ衛生・PEG ReDoS Self-SAST ルールパック)](./1320-compiler-hygiene-and-peg-redos-sast-rule-pack.md)
- 後続 Issue:
  - [Issue #1298 (Phase O2: MIR 有界 e-graph・C99 ローカル SRA・選択的 1-CFA)](../../1298-opt-o2-mir-bounded-egraph-c99-sra-and-selective-1cfa.md)
  - [Issue #1299 (Phase O3: 静的一意性解析・GC 互換限定 FBIP・スコープリージョン推論)](../../1299-opt-o3-static-uniqueness-fbip-and-region-inference.md)
  - [Issue #1300 (Phase O4: MIR 汎用ループ展開＆SLP 自動ベクトル化)](../../1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)
  - [Issue #1301 (Phase O5: Graph Coloring・DAG 命令スケジューリング＆宣言的 Peephole)](../../1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)

---

## 3. 実施した主な変更 / Changes Applied
1. **6 大モノリス Pass 群の物理分割**: 上記表のとおり全 6 グループを責務別モジュールへ分割し、[sources.mk](../../../../mk/sources.mk) および [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm) のロード順を同期更新した。`WASM_COMPILER_LIR_SRCS` 等の Wasm 派生境界は維持。
2. **宣言的 Picopass / Femtopass 規則 13 件の追加**: `049_loop_fusion.scm` のガードは実在述語 `fusion-pure-unary?` / `fusion-pure-binary?` を参照するよう AOT リンク検証で整合化。
3. **Pass 依存 DAG 契約の厳格化 ([pass_manager.scm](../../../../src/core/pass_manager.scm))**:
   - `init-default-pass-registry!` の全未設定パス（`pass-010-library`〜`pass-132b-lower-mir-to-mach`, `pass-c99-lower-*`）を `make-pass-descriptor-with-opts` へ移行し、登録済み解析プロパティのみによる `:requires` / `:preserves` / `:invalidates` 契約を完全記述。
   - 分割されたサブパス `pass-128b-hot-cold-split`（カテゴリ `'lir-subpass`）、`pass-133n-c99-pco`、`pass-133o-c99-entry-dedup` を独立登録。
   - `check-pass-registry-contracts`（非送出述語）および `validate-pass-registry-contracts`（検証エラー送出）を追加し、[module_header.scm](../../../../src/core/module_header.scm) にエクスポート。
4. **回帰テスト拡充 ([test_pass_manager.scm](../../../../tests/compiler/test_pass_manager.scm) Group 15)**:
   - `*aot-native-pipeline-passes*` および新規サブパスへの契約検証、未知解析プロパティ拒否の負例、追加 13 規則の `*nanopass-rules*` 登録確認、分割後 picopass 群に対する `auto-bisect-picopasses` 故障規則特定を検証。

---

## 4. 検証結果 / Verification Results
Target Branch: `feat/1297-opt-o1-nanopass-picopass-decomposition`

| 検証ゲート | 結果 |
|---|---|
| `make verify_zero_gauche` | PASS |
| `make lint_sexpr` / `make test_lint_sexpr` | PASS (`740` files balanced / `29/29`) |
| `make verify_module_headers` / `make test_verify_module_headers` | PASS (`0 errors` / `17/17`) |
| `make verify_wasm_stubs_parity` | PASS (`26` / `35` / `7` + `11`) |
| `make test_r7rs_traceability` | 100% PASS (`202` `.sld` / `86` `.scm`) |
| `PROTEUS_BASELINE_REF=74d5da6 make check_scheme_no_diff` | PASS (**`0 diff lines`**) |
| `make test_nanopass` | PASS (`48/48`) |
| `make test_pass_manager` | PASS (**`214/214`**, Group 15 含む) |
| `make test_pass_manager_cache_invalidation` | PASS (`85/85`) |
| `test_000..test_132` & `test_143_backend_x86_peephole` | ALL PASS (`test_143`: `49/49`) |
| `make test_self_sast` | PASS (`169/169`) |
| `make proof_check` | PASS (`pco-bce=3 pco-fuel=6`, `PROOF_CONTRACTS_OK`, 0B erasure) |
| `make test_c99_pco_e2e` | PASS (`9/9`, `pco-alias=1`, `c99-bce=2 pco-bce=2`, `t3_aliased pco-alias=0`) |
| `make test_c99_large_tu_budget` | PASS (`rss=304MB`, `3336ms`, 4-way `1219MB < 2560MB`, CWE-400 `358ms`/`158MB`) |
| `make test_cpython_tu_budget` | PASS (`6/6`: `parser.c` `502MB`/`5477ms`, `unicodeobject.c` `481MB`/`5363ms`, `posixmodule.c` `361MB`/`3505ms`, `pylifecycle.c` `317MB`/`3139ms`, `pystate.c` `398MB`/`3156ms`, `ceval.c` `265MB`/`2785ms`) |
| `make test_ir_verify_parallel` | `21/22` PASS（`HIR Verify V3 26/26`, `IR Verify V2 38/38`, `verify-ir CLI 25/25`, `BV Solver 42/42` 等）※ |
| `BOOTSTRAP_JOBS=2 ./bootstrap.sh` | **PASS**（Stage 0a Self-SAST `0`, Stage 0b `pco-bce=3 pco-fuel=6`, Stage 0c Self-DAST `83/83`, 全 14 モジュール・`proteus_kernel_stdlib`・最終 ELF `stage2-modular == stage3-modular` ビット完全一致、SHA-256: `aab767abfb3b1987470df31f617b43595a6bd081f637063dd451923797fa1768`） |
| `make -j4 jit cng vm` | PASS |
| `test_c99_int_lowering` / `test_c99_e2e` / `test_c99_pch_opt` / `test_runtime` / `test_in_memory_pipeline` | ALL PASS (`72/72` / PASS / `28/28`+`18/18` bit-identical / `27/27` / `6/6`+CLI CWE-22/78) |

> [!NOTE]
> ※ 本 Issue と無関係な既知の既存失敗 2 件を記録:
> 1. `tests/passes/test_133_lir_peephole.scm`（`C99 slot compaction packs -80 up to -40` および `#991`）: Issue `#1280`（`5786d6c`）で散在オフセット圧縮を `134_lir_frame_finalize.scm` へ統合したことに伴う未更新アサーション。
> 2. `test_self_dast_smoke`（`Unsupported LIR instruction in Reference VM: %proof-seal`）: Issue `#1311` 以降の `src/vm/lir_interpreter.scm` 側 `%proof-seal` 未対応。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] 上記 6 大モノリス Pass 群が単一責務 Nanopass / `define-picopass` / `define-femtopass` 構成へ物理分割されること
- [x] `src/core/pass_manager.scm` の `:requires` / `:preserves` / `:invalidates` メタデータが全分割パスで完全記述され、DAG 整合性チェックおよび `auto-bisect-picopasses` 単体テストが PASS すること
- [x] `make verify_module_headers`（0 errors）、`make verify_wasm_stubs_parity`、`make lint_sexpr`、`make verify_zero_gauche`、および `make test_self_sast` が PASS すること
- [x] `make check_scheme_no_diff`（0 diff）、`make test_nanopass`、`make test_pass_manager`（`214/214`）、`make test_ir_verify_parallel`（`21/22`、残 1 件は `#1311` 由来の既知既存項目）、`make proof_check`（`pco-bce=3 pco-fuel=6` 維持）、`make test_c99_pco_e2e`（`pco-alias=1` 維持）が PASS すること
- [x] `make test_c99_large_tu_budget` および `make test_cpython_tu_budget` が PASS し、コンパイル時間・RSS の有意な退行がないこと
- [x] `./bootstrap.sh`（3-stage 自己ホスティング `stage2 == stage3` ビット完全一致）が PASS すること
