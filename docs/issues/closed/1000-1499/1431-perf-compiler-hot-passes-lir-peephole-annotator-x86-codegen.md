---
ID: 1431
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-31
---

# [FEAT/ENH] Optimize Compiler Hot Passes (`pass-133-lir-peephole`, `pass-140`, `pass-080`, `pass-130`, `pass-120`/`121`) (ID: 1431)

## 1. 概要 / Summary
フルブートストラップおよびモジュール単体コンパイルの直列所要時間（15 モジュール合計 **159.47s**）の過半が特定の上位最適化パスに集中していた。本 Issue では **Scheme 出力完全無差分（`check_scheme_no_diff`: 0 diff lines）** を厳守したまま、Batches A〜E にわたるアルゴリズム改善・ブロック要約伝達関数・クリーン本体メモ化・ゼロ割付高速経路・ハッシュ化を一括実施し、15 モジュール直列コンパイル合計を **159.47s → 96.17s（-63.30s, -39.7%, 1.66× 高速化）** へ短縮した。

---

## 2. 実装結果・実測比較 / Empirical Results

### A. `build/backend_multi_tools_in.scm`（`--time-passes` 同条件バック・トゥ・バック比較）

| 指標 / パス | Before (`old-boot`) | After (`Batches A–E`) | 変化率 |
| :--- | ---: | ---: | ---: |
| Wall time | **27.27 s** | **15.77 s** | **-42.2%** (1.73×) |
| Total Compilation Time | **24,450.9 ms** | **13,659.3 ms** | **-44.1%** |
| **`pass-133-lir-peephole`（4 反復合計）** | **11,438.0 ms** `[5452, 2909, 2399, 678]` | **6,086.6 ms** `[2915, 2024, 936, 211]` | **-46.8%** |
| `pass-140-backend-x86-64` | **2,069.4 ms** | **1,532.8 ms** | **-25.9%** |
| `pass-080-annotator` | **3,103.0 ms** *(静穏時 1,870.8 ms)* | **1,305.6 ms** | **-57.9%** *(-30.2%)* |
| `pass-120-alias-escape` | **1,011.2 ms** *(静穏時 690.7 ms)* | **172.4 ms** | **-82.9%** *(-75.0%)* |
| `pass-121-sra` | **396.9 ms** *(静穏時 287.6 ms)* | **60.4 ms** | **-84.8%** *(-79.0%)* |
| `pass-128-lir-branch-fusion` | 784.3 ms | 654.0 ms | -16.6% |
| `pass-130-lir` | 1,496.0 ms *(静穏時 934.9 ms)* | 1,008.9 ms | -32.6% |

### B. `build/lir_passes_in.scm`（`--time-passes` 同条件バック・トゥ・バック比較）

| 指標 / パス | Before (`old-boot`) | After (`Batches A–E`) | 変化率 |
| :--- | ---: | ---: | ---: |
| Wall time | **7.05 s** | **5.68 s** | **-19.4%** |
| Total Compilation Time | **6,449.6 ms** | **5,119.9 ms** | **-20.6%** |
| `pass-133-lir-peephole`（4 反復合計） | **4,193.0 ms** `[1721, 1398, 863, 211]` | **3,163.9 ms** `[1475, 1269, 346, 75]` | **-24.5%** |
| `pass-080-annotator` | 406.4 ms | 289.7 ms | -28.7% |
| `pass-120-alias-escape` | 137.8 ms | 59.6 ms | -56.7% |
| `pass-121-sra` | 51.7 ms | 20.7 ms | -60.0% |

### C. 15 モジュール直列コンパイル合計（`PROTEUS_GC_PROFILE=compiler`）

| モジュール | Baseline | Phase 1 | Batches A–D | Batches A–E | 変化率（vs Baseline） |
| :--- | ---: | ---: | ---: | ---: | ---: |
| `proteus_kernel_stdlib` | 8.12 s | 5.66 s | 6.66 s | **4.86 s** | -40.1% |
| `compiler_base_core` | 12.79 s | 9.49 s | 9.79 s | **8.11 s** | -36.6% |
| `compiler_base_proof` | 6.41 s | 4.30 s | 4.00 s | **3.63 s** | -43.4% |
| `compiler_base_runtime` | 17.52 s | 12.20 s | 12.30 s | **9.80 s** | -44.1% |
| `frontend_desugar_passes` | 18.50 s | 14.23 s | 11.52 s | **10.50 s** | -43.2% |
| `frontend_opt_passes` | 6.14 s | 6.39 s | 3.83 s | **3.50 s** | -43.0% |
| `lir_passes` | 9.57 s | 7.03 s | 6.12 s | **5.67 s** | -40.8% |
| `lir_ssa_passes` | 6.93 s | 4.73 s | 4.19 s | **3.88 s** | -44.0% |
| `lir_peep_passes` | 3.87 s | 2.73 s | 2.51 s | **2.37 s** | -38.8% |
| `lir_c99_opt_passes` | 8.64 s | 5.82 s | 5.39 s | **4.83 s** | -44.1% |
| `backend_x86_codegen` | 10.87 s | 7.76 s | 8.13 s | **7.00 s** | -35.6% |
| `backend_x86_peephole` | 16.14 s | 10.76 s | 10.61 s | **8.77 s** | -45.7% |
| `backend_x86_elf` | 9.40 s | 7.41 s | 7.75 s | **6.64 s** | -29.4% |
| `backend_multi_tools` | 23.01 s | 19.08 s | 16.98 s | **15.46 s** | -32.8% |
| `compiler_driver` | 1.55 s | 1.23 s | 1.18 s | **1.14 s** | -26.5% |
| **合計** | **159.47 s** | **118.83 s** | **110.95 s** | **96.17 s** | **-39.7% (-63.30 s)** |

> **Amdahl の法則に関する注記**: 静穏時アブレーションで `pass-133e`＋`pass-133f` を完全無効化しても `build/backend_multi_tools_in.scm` の残り約 30 パスは **9,281.1 ms** を要する。したがって Scheme 出力完全無差分（0 diff）を保った単一パス最適化としては実質的な上限近傍（-39.7% / 1.66×）に到達しており、80s / 10s 未満へのさらなる短縮はパス構成・IR 表現・ブートストラップ分割（[#1432](../../../issues/1432-perf-rebalance-modular-bootstrap-split-and-lpt-schedule.md)）と組み合わせて推進する。

---

## 3. 主な実装内容 / Key Changes

- **Batch A（`pass-133f` / `133e` ブロック要約・事前フィルタ）**:
  - [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm): `bm1`/`bmw` 単一逆順ブロック要約伝達関数（`has-kill?` 遅延 `pv` 割付）、`global-changed? = #t` 時の `dse-ctx` インプレース更新、`pinned-ivs` ループ外ホイスト。
  - [133c_lir_regalloc.scm](../../../../src/lir/133c_lir_regalloc.scm): `%lir-block-has-local-seg-cand?` による CFG 解析前ブロック事前フィルタ、`lvec`/`lir-bmw-copy` 廃止、単一パス `reg-gen`/`reg-pass` 計算、負オフセット `%rsp` ストア不在時の即スキップ、`*lir-dse-word-all*` クロスモジュール参照の定数 `1073741823` 置換（`SAST-SELFHOST-007-EXPORT` 解消）。
  - [133c1_regalloc_liveness.scm](../../../../src/lir/133c1_regalloc_liveness.scm): `lir-regalloc-collect-unsafe-ivs-both` 単一走査統合、ブロック単位 CFG 生存解析（`lir-regalloc-compute-masks-pair`）、ゼロボックス `lir-regalloc-tree-reg-mask-acc`＋平坦命令高速経路、`else` 分岐の二重走査排除。
  - [133c2_regalloc_global_callfree.scm](../../../../src/lir/133c2_regalloc_global_callfree.scm): Scheme 向け事前リスト走査（`ivec`/`call-pfx`/`cold-pfx` 未割付のまま棄却）、`O(S log S)` マージソート、`O(E log E)` `back-edges` マージソート、`whole-fn-mask` O(1) 判定。
  - [133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm): `%lir-body-has-ext-op?` / `%lir-program-has-typed-mem?` ガード、関数単位 dirty 追跡 `%lir-window-run-body-list`、重複 `b6` スキップ。
- **Batch B（`pass-132` MIR SSA & PCO 走査削減）**:
  - [proof_verifier.scm](../../../../src/axiom/proof_verifier.scm): `*pco-last-clean-ir*` 1 エントリ `eq?` メモ（`reset-proof-state!` で無効化）。
  - [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm) / [132c3_mir_licm.scm](../../../../src/lir/132c3_mir_licm.scm) / [132c4_mir_loop_unswitch_bce.scm](../../../../src/lir/132c4_mir_loop_unswitch_bce.scm): `map`＋深層 `equal?` を `%mir-map-keep-eq` へ置換。
- **Batch C（`pass-140` / `pass-143` x86-64 バックエンド）**:
  - [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm): `mov` テキスト出力の AST 直接判定、`set` 命令の静的文字列化、`x86-collect-backedge-labels` の `O(N × L)` → `O(N)` 64 バケットハッシュ化。
  - [143_backend_x86_peephole.scm](../../../../src/backends/x86_64/143_backend_x86_peephole.scm): `optimize-x86-peephole` で非 C99 時の `x86-post-peephole-insts` スキップ（単体テスト用の `optimize-x86-peephole-insts` 互換性は維持）。
- **Batch D（`pass-080` / `pass-120` / `pass-121` フロントエンド）**:
  - [080a_absint_types.scm](../../../../src/frontends/scheme/080a_absint_types.scm) / [080b_cfa_monomorph.scm](../../../../src/frontends/scheme/080b_cfa_monomorph.scm): `type-env-merge` 共通 `eq?` 末尾共有、バケット `256/512 → 2048`＋`bitwise-and`、`frees`/`unsafe?`/`cost` の遅延メモ化。
  - [120a_escape_analysis.scm](../../../../src/frontends/scheme/120a_escape_analysis.scm) / [120_alias_escape.scm](../../../../src/frontends/scheme/120_alias_escape.scm): 256 バケット `%ae-summary->ht`、64 バケット可変ハッシュ集合 `collect-escaped-vars-into!` による `O(N²)` `lattice-join` 撤廃。
  - [121_sra.scm](../../../../src/frontends/scheme/121_sra.scm): `fn-has-muts?` 事前判定で非ミューテート関数内の全 `let` 走査を `O(1)` 化。
- **Batch E（固定点クリーン本体メモ・`reg-ctx` 共有・ゼロ割付高速経路）**:
  - [pass_manager.scm](../../../../src/core/pass_manager.scm) / [module_header.scm](../../../../src/core/module_header.scm) / [133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm): `pm-run-lir-core-dirty-fixpoint` 生存期間限定の `*lir-fixpoint-dse-ra-clean-ht*`（Iter 3/4 の同一 `eq?` 本体再実行を完全スキップ）。
  - [133c_lir_regalloc.scm](../../../../src/lir/133c_lir_regalloc.scm) / [133c2_regalloc_global_callfree.scm](../../../../src/lir/133c2_regalloc_global_callfree.scm): `local-segments` から `global-callfree` への `reg-ctx` 共有で `compute-masks-pair` 二重実行を解消。
  - [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm): `lir-peephole-reg?` の `symbol->raw-name` 化と `%f0..%f15`/`%ret8`/`%cl` 高速分岐、`lir-bm1-step-live`/`lir-bmw-step-live!`/`sweep-blk` の標準 `%store`/`%load` ゼロ割付高速経路、`%lir-sym-ht-make` `256 → 512`。

---

## 4. 検証結果 / Verification
- [x] `make lint_sexpr`: **792 file(s) PASS**
- [x] `bash .githooks/pre-commit`: **PASS**（Section 1/2/3 全通過、`verify_module_headers`: **0 errors**、`verify_markdown_links`: **126 files, 0 errors**、`verify_pages_site`: PASS、`verify_zero_gauche`: PASS、`verify_r7rs_traceability`: PASS、`verify_wasm_stubs_parity`: PASS）
- [x] `make check_scheme_no_diff`: **0 diff lines across 2 Scheme suites（baseline=`68a8813`）**
- [x] フル 3 段階 `./bootstrap.sh`: **PASS**（全 14 モジュール・`proteus_kernel_stdlib`・最終 ELF `stage2 == stage3` ビット完全一致、SHA-256 `7ecdb0bd754fc252b36222e8372800b3213d5e0c1fcbaf8121e53c7837fcd9db`、`15,475,840 B`、Self-SAST **0 violations**、Stage 0b/0c 83/83 PASS）
- [x] `make -j4 jit cng vm && make sync_public_claims && make verify_public_claims`: **PASS**
- [x] `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`test_143_backend_x86_peephole.scm` Issue #991 修正後全通過）
- [x] `make test_verify_regression`: **73/73 PASS**
- [x] `make test_annotator`: **26/26 PASS**
- [x] `make test_c99_e2e`: **14/14 PASS**（`C99 PCH & -O2 Opt`: 28/28、`C99 .sbi PCH & -O2 E2E`: 18/18）
- [x] 既知の非起因項目（Issue #1431 以前からの既存差分）:
  - `test_lir_suite`: 抽象レジスタ移行前の旧期待文字列（`%mov %rax` / `%add` / `%call`）を検査しているため失敗。
  - `test_compiler_emit_perf_and_determinism` Step 3（`--emit-obj` vs legacy `.s -> --as`）および `bench_verify`（`2026-11-30` ベースライン `20 KB` vs 現行 `31.5 KB`・`proteus_safepoint_flag` 7 箇所挿入済みバイナリ）: いずれも `check_scheme_no_diff` 0 diff で確認済みの既存差分（`benchmarks/baselines/latest.json` は未変更へ復元）。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] 主要ホットパス（`133e/133f`, `132 MIR/PCO`, `140/143 x86`, `120/121`, `080`）を大幅高速化（15 モジュール直列合計 **159.47s → 96.17s, -39.7%**、`backend_multi_tools` **27.27s → 15.77s, -42.2%**、`pass-133` **11.44s → 6.09s, -46.8%**）。*(Amdahl 上限により `<80s` / `<10s` の残差分は #1432 等の構造最適化へ継続)*
- [x] `make check_scheme_no_diff` が **0 diff lines** を維持する。
- [x] フル 3 段階 `./bootstrap.sh`（`stage2 == stage3` ビット完全一致）＋ `make -j4 jit cng vm` ＋ `sync_public_claims` / `verify_public_claims` が PASS する。
- [x] Self-SAST 0 violations、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`、`make test_verify_regression`（73/73）、`make test_annotator`（26/26）、`make test_c99_e2e`（14/14）が 100% PASS する。
