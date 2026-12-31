---
ID: 1432
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-31
---

# [FEAT/ENH] Rebalance Modular Bootstrap Module Split and LPT Schedule (ID: 1432)

## 1. 概要 / Summary
並列モジュラービルド（Stage 1/2/3）において、モジュール粒度の極端な偏り、`MODULAR_MODULES_SCHED` のスケジュール逆転、`proteus_kernel_stdlib.o` の末尾配置、および **GNU Make の 2-wave 停滞（全 `.s` コンパイル完了後に全 `--as` アセンブルが同時起動し RSS/カーネル競合を起こす構造）** を解消した。

### A. 最終実測比較（Stage 1 Clean `make -j4 build/stage1-modular`）

| 構成 | Wall Time | user / sys | 最大 `.s` サイズ | 備考 |
| :--- | ---: | ---: | ---: | :--- |
| Before（14 モジュール＋stdlib、旧順・2-wave） | **73.28s** | — | **16M** (`backend_multi_tools.s`) | `backend_multi_tools` 9 番目、`stdlib` 末尾 |
| 中間（18 モジュール＋stdlib、LPT・2-wave） | 90.05s / 95.90s | 234.54s / 66.87s | **8.1M** (`compiler_base_core.s`) | 全 19 `.s` 後に `--as`（~1.2 GB RSS）4 並列で `sys=66.87s` 競合 |
| **After（18 モジュール＋stdlib、LPT＋stdlib 先頭＋1-wave 融合）** | **72.13s** | **189.40s / 53.86s** | **8.1M** (`compiler_base_core.s`, **-49.4%**) | 4 ワーカー完了時刻 `67.4 / 68.0 / 68.3 / 68.3s`（**0.9s 差**） |

- Python 1-wave 融合ベンチマーク（`-j4`, リンク別）では **61.50s**（+ `1.75s` `--ld` ≈ **63.25s**、`sum_comp=179.3s`, `sum_as=60.8s`）。2C/4T ラップトップ上でほぼ理論下限（CPU 飽和）に到達し、8/16 コア CI ランナーでは最大単一モジュール半減（`23.44s → 11.89s`）によりさらなる大幅短縮が見込める。
- フル 3 段階 `./bootstrap.sh`（Stage 0a/0b/0c＋Stage 2/3＋不動点検証＋スモーク）: **171.24s**（2m51s, `user=400.38s`, `sys=111.60s`）。

### B. 2-wave 停滞の発見（RCA）
- 従来の `build/stageN_%.s` と `build/stageN_%.o` 分離ルールでは、GNU Make が全 19 モジュールの `.s` 生成（`+0.0s..+64.5s`）を完了してから `.o` アセンブル（`+63.2s..+78.9s`）を実行していた。
- 単体 `./bin/proteus-boot --as --64` は 1.67 MB の `compiler_base_runtime.s` でも `maxrss=1.21 GB`・`3.26s`（GNU `as` `0.08s`）を消費するため、4 並列 `--as` 波でメモリ帯域・カーネル負荷が増大していた（根本の `--as` 高速化は [#1433](../../../issues/1433-perf-speedup-builtin-x86-assembler-linker-and-direct-emit-obj.md) で対応）。
- `mk/bootstrap.mk` の Stage 1/2/3 で `.scm → .s → .o` を単一レシピへ融合（CNG バッチ時および `BOOTSTRAP_IN_MEMORY=1` は分離維持）することで 2-wave 障壁を撤廃し、**95.90s → 72.13s（-23.77s, -24.8%）** へ改善した。

### C. 分割案 7 モジュールのドライラン実測（`PROTEUS_GC_PROFILE=compiler ./bin/proteus-boot`）

| モジュール（分割後） | ファイル数 | 入力 (KB) | Asm (KB) | Compile | 内蔵 `--as` | Total |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: |
| `compiler_base_eval` | 9 | 521.7 | 4,752.2 | 8.39s | 1.51s | **9.90s** |
| `compiler_base_runtime` *(縮小・`stdlib_bundle` 保持)* | 4 | 541.1 | 1,675.3 | 0.95s | 2.56s | **3.51s** |
| `frontend_expand_passes` | 9 | 254.3 | 4,327.1 | 4.33s | 1.37s | **5.70s** |
| `frontend_desugar_passes` *(縮小)* | 9 | 153.0 | 3,780.2 | 5.05s | 1.20s | **6.25s** |
| `backend_aarch64_c` | 13 | 566.5 | 4,911.1 | 4.91s | 1.84s | **6.75s** |
| `backend_wasm` | 8 | 481.4 | 5,277.6 | 3.93s | 1.66s | **5.59s** |
| `backend_multi_tools` *(縮小)* | 14 | 686.4 | 5,359.9 | 4.14s | 1.88s | **6.01s** |

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [mk/sources.mk](../../../../mk/sources.mk)
  - [mk/bootstrap.mk](../../../../mk/bootstrap.mk)
  - [mk/build.mk](../../../../mk/build.mk)
  - [bootstrap.sh](../../../../bootstrap.sh)
  - [scripts/build_manifest.sexp](../../../../scripts/build_manifest.sexp)
  - [scripts/proteus_build_core.scm](../../../../scripts/proteus_build_core.scm)
  - [src/core/module_header.scm](../../../../src/core/module_header.scm)
  - [src/core/c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
  - [docs/dev_cheatsheet.md](../../../../docs/dev_cheatsheet.md)
  - [tests/compiler/test_pure_bootstrap.sh](../../../../tests/compiler/test_pure_bootstrap.sh)
  - [tests/compiler/test_rebuild_cascades.sh](../../../../tests/compiler/test_rebuild_cascades.sh)
  - [tests/c99/test_c_ddc_determinism.sh](../../../../tests/c99/test_c_ddc_determinism.sh)
  - [1430-perf-eliminate-redundant-full-rebuild-cascades-in-mk-build.md](1430-perf-eliminate-redundant-full-rebuild-cascades-in-mk-build.md)
  - [1431-perf-compiler-hot-passes-lir-peephole-annotator-x86-codegen.md](1431-perf-compiler-hot-passes-lir-peephole-annotator-x86-codegen.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [mk/sources.mk](../../../../mk/sources.mk)
- [x] [src/core/module_header.scm](../../../../src/core/module_header.scm)
- [x] [src/core/c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)（重複エクスポート 3 件を除去）
- [x] [mk/build.mk](../../../../mk/build.mk)
- [x] [mk/bootstrap.mk](../../../../mk/bootstrap.mk)
- [x] [bootstrap.sh](../../../../bootstrap.sh)
- [x] [scripts/build_manifest.sexp](../../../../scripts/build_manifest.sexp)
- [x] [scripts/proteus_build_core.scm](../../../../scripts/proteus_build_core.scm)
- [x] [docs/dev_cheatsheet.md](../../../../docs/dev_cheatsheet.md)
- [x] [tests/compiler/test_pure_bootstrap.sh](../../../../tests/compiler/test_pure_bootstrap.sh)
- [x] [tests/compiler/test_rebuild_cascades.sh](../../../../tests/compiler/test_rebuild_cascades.sh)
- [x] [tests/c99/test_c_ddc_determinism.sh](../../../../tests/c99/test_c_ddc_determinism.sh)

---

## 4. 実装内容 / Implementation Summary
Target Branch: `feat/1432-perf-rebalance-modular-bootstrap-lpt`

1. **`src/core/module_header.scm` & `src/core/c_driver_module_header.scm`**: `*c-backend-c-tu*`, `c-backend-fn-label`, `c-param-location` の 3 シンボルを `module_header.scm` へ移設（`c_driver_module_header.scm` の重複宣言を除去し `SAST-SELFHOST-007-EXPORT` 0 エラー）。
2. **`mk/sources.mk`**: `COMPILER_BASE_EVAL`・`FRONTEND_EXPAND_PASSES`・`BACKEND_AARCH64_C_PASSES` を新設し、既存の `BACKEND_WASM_PASSES` を独立モジュール化（14 → 18 コンパイラモジュール）。`WASM_COMPILER_BASE_SRCS` / `WASM_COMPILER_FRONTEND_SRCS` は分割後変数からの `filter-out` へ更新しソース集合完全不変を維持。
3. **`mk/build.mk`**: 新規 4 モジュールの非 GC / GC ルールを追加し、`MODULAR_COMPILER_OBJS`・`C_DRIVER_OBJS`・`GC_COMPILER_PASS_OBJS`（13 → 17 本）・`build/meta/module_manifest.scm` 生成ブロックをトポロジカルリンク順で更新。
4. **`mk/bootstrap.mk`**: `MODULAR_MODULES`（18 モジュール）・`MODULAR_MODULES_SCHED`（Post-#1431 LPT 順）を更新し、`build/stage{1,2,3}_proteus_kernel_stdlib.o` を前提先頭へ移動、さらに Stage 1/2/3 の `.scm → .s → .o` を 1-wave 単一レシピへ融合（`BOOTSTRAP_WITH_PROTEUS_CNG=1` / `BOOTSTRAP_IN_MEMORY=1` 分離維持）。
5. **`scripts/build_manifest.sexp` & `scripts/proteus_build_core.scm`**: 18 モジュール定義・LPT スケジュールを同期（ドリフト 0 件）、ログ文言・コメントを `18 modules` へ更新。
6. **`bootstrap.sh`**: CNG バッチ入力ターゲット・`stage1_cng_batch.scm` LPT 順・`BOOTSTRAP_WITH_PROTEUS_CNG=1` 伝播・クイック／Stage 2/3 ループ・完了メッセージを 18 モジュールへ更新。
7. **テスト・ドキュメント更新**: `test_pure_bootstrap.sh`・`test_c_ddc_determinism.sh` を 18 モジュールへ、`test_rebuild_cascades.sh` の `170_backend_wasm.scm` 検証期待値を `gc_backend_wasm` へ、`docs/dev_cheatsheet.md` のモジュール表を更新。

---

## 5. 検証結果・完了条件 / Verification & DoD
- [x] 14 → 18 コンパイラモジュール（＋ `proteus_kernel_stdlib` = 計 19 モジュール）再分割・LPT `MODULAR_MODULES_SCHED` / `modular-schedule`・`proteus_kernel_stdlib.o` 前倒し・1-wave 融合レシピを実装し、最大 `.s` サイズ **`16M → 8.1M`（-49.4%）**、Clean Stage 1 `-j4` **`73.28s → 72.13s`**（2-wave `95.90s` 比 **-23.77s**、4 ワーカー終了差 **0.9s**）を実測記録済み。
- [x] `make verify_module_headers`: **0 errors**（`module_header.scm` 移設 3 シンボルのみ、`c_driver_module_header.scm` 重複除去）。
- [x] `./build/proteus-build check-manifest`: **0 drift**、`make test_proteus_build_orchestrator`: **6/6 PASS**（**45/45** 単体アサーション、zero `make`/`bash` masked-PATH 含む）。
- [x] `make check_scheme_no_diff`: **0 diff lines**（`baseline=ec503e3`）、`make test_proteus_codegen_preview_wasm_e2e`: **8/8 PASS**（`7,646,605 B`, `7.29 MiB < 7.5 MiB`, headroom `+212.6 KiB`, `imports=4`）。
- [x] フル 3 段階 `./bootstrap.sh`（**171.24s**）: 全 18 モジュール＋`proteus_kernel_stdlib`＋最終 ELF `stage2-modular == stage3-modular` ビット完全一致（`bin/proteus-boot`: `15,535,552 B`, SHA-256 `cf572d6930428be522292bb6c131f98efd2d42548d129dd2d017905a790388db`、Stage 0a Self-SAST 0 violations、Stage 0b PASS、Stage 0c **83/83**）＆ `make -j4 jit cng vm proteus-cc build/proteus-build`・`sync_public_claims`・`verify_public_claims` PASS。
- [x] `make test_rebuild_cascades`（**33/33**）・`make test_pure_bootstrap`（**20/20**、10 ツール遮断）・`bash .githooks/pre-commit`（PASS、`792 file(s)`, `129 files, 0 errors`）・`SKIP_STATIC_GATES=1 make test_fast`（PASS）・`make test_verify_regression`（**73/73**）全 PASS。
