---
ID: 1184
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-20
---

# [FEAT/ENH] `bin/proteus` / `bin/proteus-vm` 統合インタプリタのモジュラー分割ビルド化 ＆ ライブラリ埋め込みプロファイル（`minimal` / `standard` / `full`）導入 (ID: 1184)

## 1. 概要 / Summary

現在 [`mk/build.mk`](../../../../mk/build.mk) では `bin/proteus`（**25 MB**）および `bin/proteus-vm`（**8.5 MB**）を単一ファイルへ結合してモノリシックに毎回再コンパイルしているため、1 行の修正でも数分単位のフル再ビルドと巨大バイナリ生成が発生している。

### 事前調査で判明した実測内訳と必須技術要件

- **現行モノリシックビルド実測**:
  - `build/proteus_jit_combined.scm`: **163,253 行 / 7.4 MB**（`build/proteus_jit.s` **88 MB**、単一再コンパイル約 **5.5 分**）
    - `build/compiler_passes.scm`: **108,592 行 (66.5%)**
    - `lib/core/*.scm` (52 本) + `interpreter_large_libs.scm` (1,301 行): 約 **43,000 行 (26.3%)**
    - VM / CNG / JIT ドライバ本体（`eval.scm`, `bytecode_*.scm`, `ubc_cache.scm`, `compile_and_go.scm`, `ucng_cache.scm`, `jit.scm` 等）: 約 **11,500 行 (7.0%)**
  - `build/proteus_vm_combined.scm`: **43,526 行 / 1.8 MB**（`build/proteus_vm.s` **30 MB**）
- **必須技術要件（3 件）**:
  1. **GC 有効モジュラー `.o` 分割（`(!gc hybrid)`）**: コンパイラ側 `MODULAR_COMPILER_OBJS` は `(!gc none)` だが、インタプリタは Exact/Hybrid GC が必須。`proteus_globals_sec` / `proteus_symtab_sec` はすでに `SHF_GNU_RETAIN` マルチ `.o` 結合に対応済み（[`#1183`](1183-enable-per-function-text-sections-and-gc-sections-tree-shaking.md)）であり、Hybrid GC は未登録フレームを保守的スキャンで安全にフォールバックする。さらに関数単位セクション＋`--gc-sections` により未使用関数はリンク時に自動除去される。
  2. **マルチ `.o` 対応 `proteus_hexp_sec`（CNG ホストエクスポート表統合）**: 現在 [`src/backends/x86_64/140e_x86_runtime_stubs.scm`](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm#L748-L767) の `proteus_host_export_table` は単一 `.weak` シンボルであるため、複数 `.o` リンクでは 1 モジュール分しか残らない。`proteus_symtab_sec` と同一の `SHF_GNU_RETAIN` セクション `proteus_hexp_sec`（`__start_proteus_hexp_sec` / `__stop_proteus_hexp_sec` → `proteus_hexp_bounds`）を新設し、`(!emit-host-exports #t)` でゲートして通常 AOT バイナリの肥大化と `check_scheme_no_diff` 差分を防ぎつつ、[`src/driver/jit.scm`](../../../../src/driver/jit.scm#L853) の `cng-load-host-export-map!` が全リンク済み `.o` のホストシンボルを統合解決できるようにする。
  3. **`PROTEUS_LIB_PROFILE=minimal|standard|full` による `PROTEUS_LARGE_LIBS` 条件埋め込み**:
     - `minimal`: `PROTEUS_STD_LIBS`（R7RS-small 最小カーネル＋`eval.scm`＋`gc.scm`＋`kernel_abi.scm`）のみ静的埋め込み。`PROTEUS_LARGE_LIBS`（[`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm) 含む）・`PROTEUS_NET_LIBS`・`PROTEUS_WORKBENCH_LIBS` はすべて外部 `.sld`＋`.ubc`/`.ucng` キャッシュ経由でロード。
     - `standard`（既定互換）: `PROTEUS_STD_LIBS` + `PROTEUS_LARGE_LIBS` を静的埋め込み（Net/Workbench は外部 `.sld`、`#1151` 完了時点と同等）。
     - `full`（`PROTEUS_STATIC_EMBED=1` 時は自動昇格）: `PROTEUS_STD_LIBS` + `PROTEUS_LARGE_LIBS` + `PROTEUS_NET_LIBS` + `PROTEUS_WORKBENCH_LIBS` を完全静的埋め込み。

---

## 2. トレーサビリティ ＆ セキュリティ評価 / Traceability & Security

- 関連資料:
  - [DSN-33-12: 階層型パス ＆ 分割コンパイル基盤](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-43: Futamura Projection Scheme インタプリタ合成](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [Issue #1148: 段階 2a 探索パス・frozen-modules・`PROTEUS_STATIC_EMBED` 切替基盤 (Closed)](1148-add-library-search-path-cwe22-and-frozen-modules-controls.md)
  - [Issue #1151: 段階 4 カーネル ABI バージョニング ＆ Workbench 分離 (Closed)](1151-add-kernel-abi-versioning-declarative-jit-intrinsics-and-full-library-decoupling.md)
  - [Issue #1182: `PROTEUS_STD_LIBS` 最小カーネル層 2 層分割 (Closed)](1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)
  - [Issue #1183: 内蔵アセンブラ／ELF64 関数単位セクション保持 ＆ `--gc-sections` 実効化 (Closed)](1183-enable-per-function-text-sections-and-gc-sections-tree-shaking.md)
  - [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md)

### 脅威分析・セキュリティ・ABI 安全性要件

- **`proteus_hexp_sec` の安全性（CWE-400 / CWE-787）**: `proteus_hexp_sec` に `SHF_GNU_RETAIN`（`#x200000`）を付与して `--gc-sections` による誤除去を防ぎ、`cng-load-host-export-map!` 側でエントリ数・走査上限（`<= 65536`）を検証する。また `(!emit-host-exports #t)` でゲートし、通常 AOT バイナリには不要なエクスポート表を出力しない。
- **`PROTEUS_LIB_PROFILE` 入力値検証（CWE-20）**: `Makefile` で `minimal` / `standard` / `full` のホワイトリスト検証を行い、不正値は即エラー停止する。
- **`minimal` 外部ロードの既存防御維持**: `PROTEUS_LARGE_LIBS` 外部化後も CWE-22 探索パス境界、`--no-lib-cache`、`-X frozen-modules=off`、`(proteus-abi ...)` および静的検証付き `(proteus-jit-hints ...)` の全契約を一切緩めずに維持する。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [`src/backends/x86_64/140e_x86_runtime_stubs.scm`](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm), [`src/backends/x86_64/144a_x86_assembler.scm`](../../../../src/backends/x86_64/144a_x86_assembler.scm), [`src/backends/aarch64/150_backend_aarch64.scm`](../../../../src/backends/aarch64/150_backend_aarch64.scm), [`src/backends/c/160_backend_c.scm`](../../../../src/backends/c/160_backend_c.scm), [`src/core/helpers.scm`](../../../../src/core/helpers.scm), [`src/core/c_driver_module_header.scm`](../../../../src/core/c_driver_module_header.scm), [`src/core/primitives.scm`](../../../../src/core/primitives.scm), [`src/driver/driver.scm`](../../../../src/driver/driver.scm), [`src/lir/129_lir_primitives.scm`](../../../../src/lir/129_lir_primitives.scm)（`(!emit-host-exports #t)` ディレクティブおよび `proteus_hexp_sec` / `proteus_hexp_bounds` 出力・参照）
- [x] [`src/driver/jit.scm`](../../../../src/driver/jit.scm), [`src/driver/compile_and_go.scm`](../../../../src/driver/compile_and_go.scm), [`src/driver/ucng_cache.scm`](../../../../src/driver/ucng_cache.scm), [`src/driver/proteus_large_keep_template.scm`](../../../../src/driver/proteus_large_keep_template.scm)（`cng-load-host-export-map!` / `ucng-host-abi-fingerprint` の `proteus_hexp_bounds` 読取、`*proteus-large-static-embedded*` ゲート、Tier-1 JIT R7RS 数値・等価述語リライト）
- [x] [`scripts/gen_interp_sbi.scm`](../../../../scripts/gen_interp_sbi.scm)（新規：Zero-Gauche / lint-clean `.sbi` 自動生成）
- [x] [`mk/sources.mk`](../../../../mk/sources.mk), [`mk/build.mk`](../../../../mk/build.mk), [`Makefile`](../../../../Makefile)（`PROTEUS_LIB_PROFILE=minimal|standard|full` 切替、`PROTEUS_STATIC_EMBED=1` → `full` 自動昇格、18 分割 GC 有効モジュラー `.o` ターゲット、`gc_compiler_base_core` のみ `(!emit-host-exports #t)` 付与）
- [x] [`tests/compiler/test_interp_profiles.sh`](../../../../tests/compiler/test_interp_profiles.sh)（新規）, [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)（`minimal` / `standard` / `full` ビルド・`nm`・増分再ビルド・全 5 モードスモーク検証）
- [x] [`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md)（Before/After バイナリサイズ・増分ビルド時間比較記録）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1184-modularize-proteus-interpreter-build-and-add-lib-profiles`

1. **Step 1: マルチ `.o` 対応 `proteus_hexp_sec` ＆ `(!emit-host-exports #t)` 導入**:
   - [`src/backends/x86_64/140e_x86_runtime_stubs.scm`](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) で `(!emit-host-exports #t)` 指定時に `proteus_hexp_sec, "aR", @progbits`（`name_ptr`, `sym_addr` ペア列）および `proteus_hexp_bounds`（`__start_proteus_hexp_sec` / `__stop_proteus_hexp_sec`）を出力する。
   - [`src/lir/129_lir_primitives.scm`](../../../../src/lir/129_lir_primitives.scm) および [`src/driver/jit.scm`](../../../../src/driver/jit.scm) の `cng-load-host-export-map!` を更新し、単一 `proteus_host_export_table` 互換を保ちつつ `proteus_hexp_bounds` 経由で全 `.o` のホストエクスポートを統合ロードする（上限 `<= 65536` ガード付き）。
2. **Step 2: `PROTEUS_LIB_PROFILE=minimal|standard|full` 切替基盤導入**:
   - [`Makefile`](../../../../Makefile) に `PROTEUS_LIB_PROFILE ?= standard`（不正値ホワイトリスト拒否、`PROTEUS_STATIC_EMBED=1` 時は `full` へ自動昇格）を追加する。
   - [`mk/build.mk`](../../../../mk/build.mk) に `INTERP_STD_CORE_LIBS` / `INTERP_LARGE_LIBS` および `*proteus-large-static-embedded*`（[`src/driver/proteus_large_keep_template.scm`](../../../../src/driver/proteus_large_keep_template.scm)）を追加し、`minimal` では `PROTEUS_LARGE_LIBS`・Net・Workbench を静的埋め込みから完全除外する。
3. **Step 3: `bin/proteus-vm` ＆ `bin/proteus` の GC 有効モジュラー分割 `.o` ビルド化**:
   - [`scripts/gen_interp_sbi.scm`](../../../../scripts/gen_interp_sbi.scm)（`.sbi` 自動生成）を整備し、[`mk/build.mk`](../../../../mk/build.mk) で 18 モジュールの並列・増分ビルド構成へ移行した：
     - 共通層: `interp_stdlib_gc.o`、`interp_large_gc.o`（`standard`/`full` のみ）、`interp_net_wb_gc.o`（`full` のみ）、`interp_vm_gc.o`。
     - `bin/proteus-vm`: 上記共通層＋`interp_vm_main_gc.o` を静的リンク。
     - `bin/proteus`: 上記共通層＋`gc_compiler_*.o`（13 分割並列、`(!gc hybrid)`、`gc_compiler_base_core` のみ `(!emit-host-exports #t)`）＋`interp_jit_driver_gc.o` を静的リンク。
   - `make -j4 jit vm` で 1 ファイル変更時に該当モジュールのみ再コンパイル＆高速再リンクされることを確認した。
4. **Step 4: `minimal` プロファイルでの外部 `.sld` ロード整合検証**:
   - `PROTEUS_LIB_PROFILE=minimal` にて `PROTEUS_LARGE_LIBS` 群・Net・Workbench が外部 `.sld`＋`.ubc`/`.ucng` 経由で全 5 モード（`tiered`, `cng`, `vm`, `trace`, `eval`）動作することを確認した（45/45 PASS）。
5. **Step 5: プロファイル別テストスイート整備**:
   - [`tests/compiler/test_interp_profiles.sh`](../../../../tests/compiler/test_interp_profiles.sh) および [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk) の `test_interp_profiles` ターゲットを追加した。
6. **Step 6: ベンチマーク比較 ＆ 全品質ゲート検証**:
   - Before/After バイナリサイズ（`minimal` / `standard` / `full`）およびクリーン/増分ビルド時間を [`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md) へ記録し、全品質ゲートを通過させて完了した。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `bin/proteus` および `bin/proteus-vm` が GC 有効モジュラー分割 `.o` 並列ビルド（増分再ビルド対応）で生成でき、1 ファイル変更時の再ビルド時間および `PROTEUS_LIB_PROFILE=minimal` のバイナリサイズが変更前（`25 MB` / `8.5 MB`）から大幅に削減されること。
- [x] `proteus_hexp_sec`（`SHF_GNU_RETAIN`）＋`proteus_hexp_bounds` によりマルチ `.o` リンク後の `proteus-cng` スラブ実行が全ホストシンボルを正常解決でき、通常 AOT バイナリは非影響（`check_scheme_no_diff` `0 diff`）であること。
- [x] `test_interp_profiles` にて `minimal` / `standard` / `full` のビルド・`nm` 境界・全 5 モード（`tiered`, `cng`, `vm`, `trace`, `eval`）スモークが PASS すること。
- [x] `PROTEUS_LIB_PROFILE=minimal` および `full`（`PROTEUS_STATIC_EMBED=1`）双方で `make test_r7rs_jit_cng`（`923/923×4`）および `make test_fast` が PASS すること。
- [x] Before/After バイナリサイズ・ビルド時間が [`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md) へ記録されていること。
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make verify_compiler_kernel_boundary`, `make verify_kernel_boundary`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）, `make test_verify_regression`, `make test_r7rs_aot`（`923/923`）, `bash .githooks/pre-commit` がすべて PASS すること。

---

## 6. 検証結果 / Verification Results

### 6.1 バイナリサイズ・ビルド時間実測結果

| Binary / Profile | Before (モノリシック `standard`) | After (`minimal`) | After (`standard` 既定) | After (`full` / `STATIC_EMBED=1`) |
| :--- | ---: | ---: | ---: | ---: |
| **`bin/proteus`** | 25,214,776 B | **18,385,816 B (-27.1%)** | **23,166,392 B (-8.1%)** | 23,434,976 B |
| **`bin/proteus-vm`** | 8,816,184 B | **4,330,168 B (-50.9%)** | **9,123,128 B** | 9,393,720 B |

- `proteus_hexp_sec` 最終サイズ: `0x026a50` = `158,288 B`（`9,893` エントリ、上限ガード `65,536` 以下）。
- クリーン並列ビルド（`make -j4 vm jit cng`）: `~60 s`（Before `~5m47s + VM` 比 **約 5.8×**）。
- 差分再ビルド: `src/driver/jit.scm` **`9.207 s`**（Before `~347 s` 比 **37.7×**）、`src/driver/vm_main.scm` **`0.205 s`**。

### 6.2 品質ゲート検証結果

- `./bootstrap.sh`（クリーン 3-Stage）: **PASS**（全 14 モジュール・`proteus_kernel_stdlib` `.s`/`.o`・最終 ELF `stage2-modular == stage3-modular`, SHA-256 `ef464a89b7da5b75176495e5622b140af98953721b0917cb9ea632ada0bc5b33`、`bin/proteus-boot` 更新済み）。
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_compiler_kernel_boundary verify_kernel_boundary check_scheme_no_diff`: **PASS**（518 ファイル, 27 テスト, 168 `.sld` + 67 `.scm`, `nm` Net+Workbench `0`, `0 diff` baseline=`5c0e64e`）。
- `make test_interp_profiles`: **PASS**（不正値 CWE-20 拒否、`standard`/`minimal` サイズ、`nm=0`、外部 `(scheme json)` 全 5 モード、`standard` 復帰＋`verify_kernel_boundary` PASS）。
- `minimal` 外部 `.sld` スモーク（`scheme json`, `srfi 18/19/27/106/170`, `proteus process`, `proteus net http`, `proteus workbench` × 5 モード）: **45/45 PASS**。
- `make test_fast`: **PASS**（3/3 層）。
- `make test_verify_regression`: **73/73 PASS**（Tier-1 JIT R7RS 数値・等価述語リライト `%cng-tier1-rewrite-r7rs-prims` 追加による修正後）。
- `make test_r7rs_aot`: **923/923 PASS**（12.95s, `#1064` PASS。`gc_compiler_base_core` への `(!emit-host-exports #t)` 付与により `proteus_fn_abs`/`proteus_gvar_abs` 解決確認）。
- `make test_r7rs_jit_cng`: **923/923 × 4 PASS**（`bin/proteus` 6.14s, `bin/proteus-cng` 12.95s, `--no-jit` 6.51s, `bin/proteus-vm` 5.01s, `#1063` 4/4 PASS）。
- 残存検証（コミット直前）: `bash .githooks/pre-commit` 0 exit 確認済み。

### 6.3 実装中に対処した主な不具合修正

1. **Tier-1 JIT R7RS 数値・等価述語リライト修正（[`src/driver/compile_and_go.scm`](../../../../src/driver/compile_and_go.scm)）**: Tier-1 JIT が `*cng-aot-stdlib-macros*` を経由しないため `(number? x)` / `(real? x)` 等が fixnum タグチェックに落ち flonum/rational で `#f` を返していた問題を `%cng-tier1-rewrite-r7rs-prims` 導入で解消（`test_verify_regression` `59/73 → 73/73`）。
2. **`proteus_fn_abs` / `proteus_gvar_abs` エクスポート漏れ修正（[`mk/build.mk`](../../../../mk/build.mk)）**: `(define (abs x) ...)` が `src/core/helpers.scm`（`gc_compiler_base_core.o`）にのみ定義されているため、`DEFINE_GC_PASS_MOD` に任意の第 3 引数を追加し `compiler_base_core` のみ `(!emit-host-exports #t)` を付与（`test_r7rs_aot` `920/923 → 923/923`）。
3. **クリーン 3-Stage ブートストラップ**: `build/stage1_*.o` に残留していた `#1183` 完了前オブジェクトを削除して再実行し、14 モジュール全完全一致を確認。
