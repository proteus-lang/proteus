---
ID: 1372
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] コンパイラ内部データ構造の O(1) ハッシュ化 ＆ アセンブリ出力の string-append 撤廃・ポート直接書出し高速化 (ID: 1372)

## 1. 概要 / Summary
大規模ソース（`compiler_r7rs_expanded.scm`・コンパイラ自己ホスティングモジュール・大型 C99 TU）をコンパイルする際、コンパイラ内部の $O(N^2)$ 線形連想リスト探索およびエミッタの大量 `string-append` 割付が、CPU 時間と一時ヒープ割付（GC 負荷・Peak RSS）の主要ボトルネックになっている。

### 現状実測ベースライン（2026-12-29 実測、Linux x86-64 / 4 cores、`bin/proteus-boot`）
| 計測対象 | サイズ | コンパイル時間 | Peak RSS | 備考 |
| :--- | :---: | :---: | :---: | :--- |
| `build/backend_x86_codegen_in.scm`（`--time-passes`） | `461,644 B` | `5,875.86 ms` (`6.39s` wall) | `557.6 MiB` (`571,032 KB`) | `pass-133-lir-peephole` **`3,940.25 ms` (67.1% / 4 回)**・`pass-140-backend-x86-64` **`713.30 ms` (12.1%)**・`pass-080-annotator` `312.14 ms` (5.3%)・`pass-130-lir` `187.05 ms` (3.1%) |
| `build/lir_passes_in.scm` | `516,235 B` | `5.36s` user (`6.60s` wall) | `649.4 MiB` (`664,944 KB`) | — |
| `build/stdlib_kernel_input.scm` | `1,207 B` (includes) | `5.78s` user (`6.96s` wall) | `798.1 MiB` (`817,208 KB`) | — |
| `test_c99_large_tu_budget` 合成 10,322 行 TU (`-O`) | — | `3,507 ms` | `310 MB` | 上限: `15,000 ms` / `512 MB` |

### 静的コード監査結果（`string-append` 出現数・$O(N)$ テーブル）
| バックエンドファイル | Before | After | 削減率 | 備考 |
| :--- | :---: | :---: | :---: | :--- |
| [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) | `421` | `421` | — | `emit-pieces2`〜`emit-pieces6`・`emit-pieces-list` 追加（ポート直接書出し基盤） |
| [160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm) | `282` | **`28`** | **`-90.1%`** | `(emit (string-append` **251 → 0**、L411–435 `c-inline-asm-escape` 線形 $O(L)$ 化 |
| [150b_aarch64_emit.scm](../../../../src/backends/aarch64/150b_aarch64_emit.scm) | `79` | **`14`** | **`-82.3%`** | `%arm-check-safe-sym!` CWE-116 検証維持 |
| [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm) | `77` | **`4`** | **`-94.8%`** | `140d + 150b` 合計 **`156 → 18` (-88.5%, 上限 `<= 39`)** |
| [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) | `53` | **`1`** | **`-98.1%`** | シンボル表・セーフポイント表・スタブ出力 |

### 判明した根本原因（2 点）
1. **ホットパス内の $O(N)$ 線形探索・$O(L^2)$ 文字列連結**:
   - [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm)・[133c_lir_regalloc.scm](../../../../src/lir/133c_lir_regalloc.scm)・[133c1_regalloc_liveness.scm](../../../../src/lir/133c1_regalloc_liveness.scm)・[133c2_regalloc_global_callfree.scm](../../../../src/lir/133c2_regalloc_global_callfree.scm)・[133c2_regalloc_coloring.scm](../../../../src/lir/133c2_regalloc_coloring.scm)・[133c3_regalloc_folds.scm](../../../../src/lir/133c3_regalloc_folds.scm): CFG 構築時の `lbl-map` / `lbl-idx` / `lbl-live-box`・`safe-typed-slots`、および `lir-regalloc-global-callfree` の $O(S \cdot N)$ call/cold スキャン。
   - [helpers.scm](../../../../src/core/helpers.scm): `*function-source-span-table*`、`*c99-dwarf-pinned-slots*`、`*source-file-table*`、`*function-source-loc-table*`、`*known-compiler-symbols*`、および `sanitize-label-str` の $O(L^2)$ `string-append` ループ。
   - [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm): リロケーション解決ループ内の `(member sym weak-list)`。
2. **エミッタの命令毎 `string-append` 割付**:
   - `*emit-line-sink*` が `#f`（ファイル / stdout ポート直接出力モード）である通常コンパイル経路でも、`140d`（77）・`140e`（53）・`150b`（79）・`160b`（282）が一時文字列を生成・破棄していた。

本 Issue では、これらホットテーブルを自己ホスティング準拠の適応型（`<= 12` 件は alist、`> 12` 件は 2 の冪固定バケット）$O(1)$ ハッシュテーブル＋$O(1)$ prefix sum へ置換し、x86-64 / AArch64 / Portable C エミッタのホット出力をポート直接書出し（`emit-pieces*`）へ切り替えることで、**出力バイト完全一致のまま** コンパイル速度とメモリ効率を大幅に改善した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-12 コンパイラ最適化・パス分割アーキテクチャ](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [helpers.scm](../../../../src/core/helpers.scm)
  - [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm)
  - [133c_lir_regalloc.scm](../../../../src/lir/133c_lir_regalloc.scm)
  - [133c1_regalloc_liveness.scm](../../../../src/lir/133c1_regalloc_liveness.scm)
  - [133c2_regalloc_global_callfree.scm](../../../../src/lir/133c2_regalloc_global_callfree.scm)
  - [133c2_regalloc_coloring.scm](../../../../src/lir/133c2_regalloc_coloring.scm)
  - [133c3_regalloc_folds.scm](../../../../src/lir/133c3_regalloc_folds.scm)
  - [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)
  - [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm)
  - [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)
  - [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)
  - [150b_aarch64_emit.scm](../../../../src/backends/aarch64/150b_aarch64_emit.scm)
  - [160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm)
  - [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
- 連携 Issue:
  - [Issue #1375 (コンパイル時 Peak RSS 削減 ＆ 特殊化共通予算)](../../1375-mem-compile-time-unified-spec-budget-and-source-pinning-audit.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [helpers.scm](../../../../src/core/helpers.scm)（固定バケット $O(1)$ ハッシュ化＋線形 `sanitize-label-str`＋`%sym-int-hash-1024` による相互再帰回避）
- [x] [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm) / [133c_lir_regalloc.scm](../../../../src/lir/133c_lir_regalloc.scm) / [133c1_regalloc_liveness.scm](../../../../src/lir/133c1_regalloc_liveness.scm) / [133c2_regalloc_global_callfree.scm](../../../../src/lir/133c2_regalloc_global_callfree.scm) / [133c2_regalloc_coloring.scm](../../../../src/lir/133c2_regalloc_coloring.scm) / [133c3_regalloc_folds.scm](../../../../src/lir/133c3_regalloc_folds.scm)（適応型 $O(1)$ ラベル表＋`call-pfx`/`cold-pfx` $O(1)$ prefix sum＋`slots-ht`）
- [x] [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)（`(member sym weak-list)` の 64 バケット `symbol-map` 化）
- [x] [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)（`emit-pieces2`〜`emit-pieces6`・`emit-pieces-list` 追加）
- [x] [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm)（`77 → 4`、ポート直接書出し化）
- [x] [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)（`53 → 1`、ポート直接書出し化）
- [x] [150b_aarch64_emit.scm](../../../../src/backends/aarch64/150b_aarch64_emit.scm)（`79 → 14`、`%arm-check-safe-sym!` CWE-116 検証維持）
- [x] [160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm)（`282 → 28`、`(emit (string-append` `251 → 0`＋`c-inline-asm-escape` 線形 $O(L)$ 化）
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)（`emit-pieces2`〜`emit-pieces6`・`emit-pieces-list` エクスポート同期）
- [x] [test_compiler_emit_perf_and_determinism.sh](../../../../tests/compiler/test_compiler_emit_perf_and_determinism.sh) ＆ [mk/test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile)（決定論一致・`string-append` ラチェット・性能計測テスト）

---

## 4. セキュリティ ＆ 正当性不変条件 / Security & Correctness Invariants

| 脅威 / リスク | CWE / 仕様 | 実装対策（Fail-Closed） |
| :--- | :--- | :--- |
| **出力コードの非決定性・差分発生** | Bit-Exact Determinism | 全対象ベンチマーク出力が旧 `bin/proteus-boot` とバイト完全一致、`make check_scheme_no_diff` == `0 diff`、`./bootstrap.sh` `stage2 == stage3`（SHA-256 `4efa67b6a82554b52d2d6b78aae3b69797c3b2d6cbd7d4faf1f0e854208c29eb`）、`test_backend_5way_diff` 27/27 + 5/5 一致。 |
| **`*emit-line-sink*` / `*emit-structured-mode*` 破壊** | API Compatibility | `emit-pieces*` は `(car *emit-line-sink*)` が `#f` のときのみ `write-string` / `write-char` でポート直接出力し、sink クロージャ設定時は完全な 1 行文字列を `(sink ...)` へ渡す。x86-64 / AArch64 / C 全 3 バックエンドでバイト完全一致検証済み。 |
| **相互再帰スタックオーバーフロー** | CWE-674 | モジュール AOT バイナリで `*aot-fast-sym-hash?*` が `#f` のとき `symbol->raw-name → lookup-known-compiler-symbol → symbol->hash-idx → symbol->raw-name` が発生していたため、`%sym-int-hash-1024`（`symbol->integer` 直接）＋`(eq? sym '?)` ガードでサイクルを遮断。 |
| **ラベル・文字列エスケープ弱体化** | CWE-116 | `%arm-check-safe-sym!` および GAS / C 文字列エスケープ意味論を 100% 維持。 |

---

## 5. 実測結果 / Measured Results (Before / After, 2026-12-29)

最終ブートストラップ済み `bin/proteus-boot`（SHA-256 `4efa67b6a82554b52d2d6b78aae3b69797c3b2d6cbd7d4faf1f0e854208c29eb`）での単独計測結果：

| 計測対象 | Before | After | 差分 | 出力一致 |
| :--- | :---: | :---: | :---: | :---: |
| `backend_x86_codegen_in.scm` Total | `5,875.86 ms` (`6.39s` wall) | **`4,820.00 ms`** (`5.29s` wall) | **`-1,055.86 ms` (-18.0%)** | バイト完全一致 |
| └ `pass-133-lir-peephole` (4 回計) | `3,940.25 ms` | **`3,261.61 ms`** | **`-678.64 ms` (-17.2%)** | バイト完全一致 |
| └ `pass-140-backend-x86-64` | `713.30 ms` | **`411.24 ms`** | **`-302.06 ms` (-42.3%)** | バイト完全一致 |
| `backend_x86_codegen_in.scm` Peak RSS | `571,032 KB` (`557.6 MiB`) | **`522,884 KB` (`510.6 MiB`)** | **`-48,148 KB` (-47.0 MiB / -8.4%)** | バイト完全一致 |
| `lir_passes_in.scm` | `5.36s` user / `6.60s` wall / `649.4 MiB` | **`5.11s` user / `6.13s` wall / `623.2 MiB`** | **`-0.47s` wall, `-26.1 MiB` (-4.0%)** | バイト完全一致 |
| `stdlib_kernel_input.scm` | `5.78s` user / `6.96s` wall / `798.1 MiB` | **`5.81s` user / `6.70s` wall / `694.7 MiB`** | **`-0.26s` wall, `-103.4 MiB` (-13.0%)** | バイト完全一致 |
| `compiler_base_core_in.scm` Total | `9,838.37 ms` | **`8,757.34 ms`** | **`-1,081.03 ms` (-11.0%)** | バイト完全一致 |
| └ `pass-133-lir-peephole` (4 回計) | `5,906.88 ms` | **`5,346.80 ms`** | **`-560.08 ms` (-9.5%)** | バイト完全一致 |
| └ `pass-140-backend-x86-64` | `1,032.97 ms` | **`711.52 ms`** | **`-321.45 ms` (-31.1%)** | バイト完全一致 |
| `test_c99_large_tu_budget` 10,322 行 TU `-O` | `3,507 ms` / `310 MB` | `3,550 ms` / **`307 MB`** | `-3 MB` (上限 `15,000 ms` / `512 MB`) | PASS |
| `test_c99_large_tu_budget` `-j4` sum RSS | `1,242 MB` | **`1,231 MB`** | `-11 MB` (上限 `< 2,560 MB`) | PASS |

### 検証ゲート結果
- `./bootstrap.sh`（3-stage `stage2 == stage3`・14 モジュール＋`proteus_kernel_stdlib.{s,o}`＋最終 ELF 完全一致）: **PASS**（`2m56s`, SHA-256 `4efa67b6a82554b52d2d6b78aae3b69797c3b2d6cbd7d4faf1f0e854208c29eb`）
- `make -j4 jit cng vm`・`make -j4 proteus-cc`: **PASS**
- `bash .githooks/pre-commit`（`verify_zero_gauche`, `lint_sexpr` 750/750, `verify_module_headers` 0 errors, `verify_r7rs_traceability`, `verify_wasm_stubs_parity`, `verify_public_claims`, `verify_md_links` 146 files / 0 errors, `verify_pages_site`）: **PASS**
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**
- `make test_verify_regression`: **PASS**
- `make test_compiler_emit_perf_and_determinism`: **PASS**（`140d+150b = 18 <= 39`, `140e = 1 <= 10`, `160b (emit (string-append = 0`, 3 バックエンド sink バイト完全一致）
- `make test_c99_large_tu_budget`: **PASS**
- `make test_backend_5way_diff`: **PASS**（27/27＋negative self-test 5/5）
- `make check_scheme_no_diff`: **PASS**（`0 diff`）

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `140d_x86_emit.scm` および `150b_aarch64_emit.scm` のホット出力経路から `string-append` が合計 **`>= 75%` 削減（`156 → 18`, -88.5%）** され、直接ポート出力と `*emit-line-sink*` 出力がバイト完全一致すること
- [x] `helpers.scm`・`133a_lir_window_dse.scm`・`133c`/`133c1`/`133c2`/`133c3`・`144a_x86_assembler.scm` の特定済み $O(N^2)$ 探索・$O(L^2)$ 連結が適応型 $O(1)$ / $O(L)$ 化され、`pass-133-lir-peephole`＋`pass-140-backend-x86-64` 時間・`backend_x86_codegen_in.scm`・`test_c99_large_tu_budget` のコンパイル時間／Peak RSS 改善幅が実測記録されること
- [x] `make test_compiler_emit_perf_and_determinism`・`make check_scheme_no_diff`（`0 diff`）・`make test_backend_5way_diff`・`make test_c99_large_tu_budget`・`./bootstrap.sh`（`stage2 == stage3`）・`make -j4 jit cng vm`・`bash .githooks/pre-commit`・`SKIP_STATIC_GATES=1 make test_fast`・`make test_verify_regression` がすべて PASS すること
