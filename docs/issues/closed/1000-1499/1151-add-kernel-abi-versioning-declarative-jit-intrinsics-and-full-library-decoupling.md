---
ID: 1151
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-20
---

# [FEAT/ENH] 段階 4: カーネル層 ABI バージョニング・宣言的 JIT 昇格契約（intrinsic 方式）および残余外部ライブラリの段階的分離 (ID: 1151)

## 1. 概要 / Summary

完了済みの [Issue #1182](1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)（コンパイラ向け最小カーネル `PROTEUS_KERNEL_LIBS` 16 ファイル分離 ＆ `make verify_compiler_kernel_boundary`）および [Issue #1147](1147-unify-builtin-library-registry-ssot-from-sld.md)〜[Issue #1150](1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md) で確立した外部 `.sld`＋キャッシュ基盤を処理系全体へ拡張するため、以下を実施する：
1. **カーネル層 vs ライブラリ層の厳格な境界監査の拡張**: `#1182` のコンパイラ境界をランタイムカーネル全体へ拡張し、`make verify_kernel_boundary` で非巡回 DAG（カーネル層 → 外部ライブラリ層参照 0 件）と外部化済み Net/Workbench シンボルのゼロ埋め込みを恒久保証する。
2. **バージョン付きカーネルプリミティブ ABI**: カーネル層がライブラリ層へ提供するプリミティブ（`sys-*`, `%*`）とバージョン定数（`*proteus-kernel-abi-version*`）を `lib/core/kernel_abi.scm` に単一定義し、非互換な外部ライブラリ読み込みをロード時に構造化エラーで拒否する。
3. **宣言的 JIT 昇格契約（静的検証付き HotSpot intrinsic 方式）**: 現在 [`src/vm/bytecode_compiler.scm`](../../../../src/vm/bytecode_compiler.scm#L608)（`*vm-tier1-alloc-prims*`）および [`src/driver/compile_and_go.scm`](../../../../src/driver/compile_and_go.scm#L1434-L1463)（`*cng-tier1-unsafe-host-externs*` / `%cng-tier1-safe-host-extern?`）でハードコードされている昇格許可・隔離判定を、`.sld` 側の宣言＋静的呼び出しグラフ検証ゲートへ統合する。
4. **`PROTEUS_WORKBENCH_LIBS` の外部 `.sld` 分離（`#1149` 実証パターン適用）**: `PROTEUS_WORKBENCH_LIBS`（`stage`, `frame`, `workbench`）を既定 `PROTEUS_STATIC_EMBED=0` ビルドから外部 `.sld` 分離する。残余 `PROTEUS_LARGE_LIBS` のプロファイル別分割ビルドは後続の [Issue #1184](../../1184-modularize-proteus-interpreter-build-and-add-lib-profiles.md) と明確に役割分担する。

### 事前調査で判明した必須設計ポイント（4 件）
1. **`lib/core/kernel_abi.scm` 新設（SSOT バージョン ＆ プリミティブ分類表）**: `*proteus-kernel-abi-version*`（初期値 `1`）、`proteus-kernel-abi-compatible?`、および `*proteus-kernel-prim-classes*`（`'pure` / `'alloc-gc-safe` / `'unsafe-io-or-control`）を単一定義し、[`src/vm/bytecode_compiler.scm`](../../../../src/vm/bytecode_compiler.scm#L608)（`*vm-tier1-alloc-prims*`）および [`src/driver/compile_and_go.scm`](../../../../src/driver/compile_and_go.scm#L1434)（`*cng-tier1-unsafe-host-externs*`）と整合させる。さらに [`src/vm/ubc_cache.scm`](../../../../src/vm/ubc_cache.scm) のキャッシュキーへ `*proteus-kernel-abi-version*` を組み込み、ABI 更新時の自動無効化を保証する。
2. **`.sld` `(proteus-abi <min> [<max>])` 宣言のランタイム ＆ AOT 両側検証**: [`lib/core/eval.scm`](../../../../lib/core/eval.scm)（`%eval-load-dynamic-library`）および [`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm)（Pass 010）の双方で `(proteus-abi ...)` を検証し、非互換時はライブラリ名・要求範囲・ホストバージョンを含む構造化エラーでフェイルクローズ拒否する。
3. **静的呼び出しグラフ検証付き `(proteus-jit-hints (safe <fn> ...))` ゲート**: `.sld` 内の `(proteus-jit-hints ...)` をそのまま信用せず、同一ライブラリ内の定義から推移的呼び出しグラフを静的解析（サイクル・深度上限ガード CWE-674 付き）し、全推移的呼び出し先が `pure` / `alloc-gc-safe` / 検証済み安全手続のみである場合のみ `*proteus-verified-jit-safe-syms*` へ登録する。`unsafe-io-or-control`・未知シンボル・動的マクロを含む偽装ヒントは診断付きで `unsafe` へフェイルクローズ降格する。
4. **`PROTEUS_WORKBENCH_LIBS` 分離 ＆ `make verify_kernel_boundary`**: 旧 `src/driver/proteus_workbench_libs.scm` は [Issue #1147](1147-unify-builtin-library-registry-ssot-from-sld.md) で廃止済み。`#1149` の `PROTEUS_NET_STATIC_*` と同一構造で `PROTEUS_WORKBENCH_STATIC_SRCS` / `PROTEUS_WORKBENCH_STATIC_REG` / `build/gen_proteus_workbench_keep.scm`（`--mode=keep-fn`, `*proteus-workbench-static-embedded*`）を [`mk/build.mk`](../../../../mk/build.mk) へ導入し、既定 `PROTEUS_STATIC_EMBED=0` ビルドから `wb_*` / `stage_*` をゼロ埋め込み化する（`PROTEUS_STATIC_EMBED=1` 互換維持）。また `#1182` の `verify_compiler_kernel_boundary` を拡張した `make verify_kernel_boundary` を新設し、カーネル層（`PROTEUS_KERNEL_LIBS` + `kernel_abi.scm`）からの逆依存 0 件および外部化済み Net/Workbench シンボルのゼロ埋め込みを CI ゲート化する。

---

## 2. トレーサビリティ ＆ セキュリティ評価 / Traceability & Security

- 関連資料:
  - [DSN-33-43: Futamura Projection Scheme インタプリタ合成](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [Issue #1124: Tier-1 JIT 昇格拡大 (Closed)](1124-expand-tiered-jit-tier1-promotion-for-bytevector-string-and-srfi.md)
  - [Issue #1147: 段階 1 `.sld` SSOT 登録表自動生成 (Closed)](1147-unify-builtin-library-registry-ssot-from-sld.md)
  - [Issue #1148: 段階 2a 探索パス・CWE-22・frozen-modules 基盤 (Closed)](1148-add-library-search-path-cwe22-and-frozen-modules-controls.md)
  - [Issue #1149: 段階 2b `(proteus net ...)` 外部 `.sld` 分離 (Closed)](1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)
  - [Issue #1150: 段階 3 ライブラリ単位 `.ubc`/`.ucng` キャッシュ ＆ 分割 `.o` リンク (Closed)](1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)
  - [Issue #1182: `PROTEUS_STD_LIBS` 最小カーネル層 2 層分割 (Closed)](1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)
  - [Issue #1184: `bin/proteus` モジュラー分割ビルド化 ＆ プロファイル導入 (後続)](../../1184-modularize-proteus-interpreter-build-and-add-lib-profiles.md)
  - [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md)

### 脅威分析・セキュリティ要件

- **偽装 JIT 昇格ヒント（メモリ破壊・燃料迂回リスク / CWE-20・CWE-674）**: 外部 `.sld` が `(proteus-jit-hints (safe foo))` と宣言しても無条件に信頼しない。静的呼び出しグラフ検証（再帰サイクル検出＋深度上限ガード付き）により、`foo` が推移的にカーネルの `pure` / `alloc-gc-safe` プリミティブおよび検証済み安全手続のみを呼ぶこと（`sys-accept`, `call/cc`, `eval`, `green-wait-*`, `process-fork` 等の `unsafe-io-or-control` や未知シンボル・動的マクロが 0 件）を証明できなければ、ヒントを拒否して `unsafe` にフェイルクローズ降格する。
- **ABI バージョン不一致（未定義動作・クラッシュ / CWE-829）**: `.sld` の `(proteus-abi <min> [<max>])` がホストの `*proteus-kernel-abi-version*` と非互換な場合、ランタイム（`eval.scm`）および AOT（`010_library.scm`）双方でライブラリ名・要求範囲・ホストバージョンを明示した構造化エラーによりフェイルクローズ拒否する。さらに `.ubc` キャッシュキーへ `*proteus-kernel-abi-version*` を含め、ABI 更新時の古いキャッシュ再利用を防止する。
- **カーネル境界ドリフト**: `make verify_kernel_boundary`（`#1182` の `verify_compiler_kernel_boundary` 拡張）で、カーネル層から Layer 1 / Large / Net / Workbench への逆依存 0 件および既定ビルドにおける Net/Workbench シンボルゼロ埋め込みを CI で自動遮断する。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [`lib/core/kernel_abi.scm`](../../../../lib/core/kernel_abi.scm)（新規：`*proteus-kernel-abi-version*`、`proteus-kernel-abi-compatible?`、`proteus-validate-abi-decl!`、プリミティブ分類表、静的呼び出しグラフ検証ゲート `proteus-verify-and-register-jit-hints!` の SSOT）
- [x] [`lib/core/eval.scm`](../../../../lib/core/eval.scm), [`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm), [`src/core/module_header.scm`](../../../../src/core/module_header.scm)（`.sld` の `(proteus-abi <min> [<max>])` 検証、`(proteus-jit-hints ...)` パース＆検証登録、extern 宣言）
- [x] [`src/vm/ubc_cache.scm`](../../../../src/vm/ubc_cache.scm)（`.ubc` キャッシュキーへの `*proteus-kernel-abi-version*` 編入；`src/vm/bytecode_compiler.scm` は変更不要で `kernel_abi.scm` と整合）
- [x] [`src/driver/compile_and_go.scm`](../../../../src/driver/compile_and_go.scm), [`src/driver/jit.scm`](../../../../src/driver/jit.scm), [`src/driver/ucng_cache.scm`](../../../../src/driver/ucng_cache.scm), [`lib/proteus/workbench.sld`](../../../../lib/proteus/workbench.sld)（`%cng-tier1-safe-host-extern?` の `proteus-kernel-prim-class` 連携、`proteus-workbench-static-keep-list` 分離、`*proteus-workbench-static-embedded*` ゲート、`(scheme cxr)` 補完）
- [x] [`mk/sources.mk`](../../../../mk/sources.mk), [`mk/build.mk`](../../../../mk/build.mk), [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk), [`Makefile`](../../../../Makefile)（`PROTEUS_WORKBENCH_STATIC_*` / `build/gen_proteus_workbench_keep.scm` 分岐、`verify_kernel_boundary` / `test_kernel_abi_and_jit_intrinsics` ターゲット追加、`lib/core/kernel_abi.scm` 編入）
- [x] [`src/driver/entries/stdlib_kernel_entry.scm`](../../../../src/driver/entries/stdlib_kernel_entry.scm), [`src/driver/entries/stdlib_kernel_gc_entry.scm`](../../../../src/driver/entries/stdlib_kernel_gc_entry.scm), [`src/driver/entries/stdlib_entry.scm`](../../../../src/driver/entries/stdlib_entry.scm), [`src/driver/entries/stdlib_gc_entry.scm`](../../../../src/driver/entries/stdlib_gc_entry.scm), [`src/driver/entries/entry_core.scm`](../../../../src/driver/entries/entry_core.scm)（`lib/core/kernel_abi.scm` include 追加）
- [x] [`tests/compiler/test_gen_lib_registry.scm`](../../../../tests/compiler/test_gen_lib_registry.scm), [`tests/compiler/test_kernel_abi_and_jit_intrinsics.scm`](../../../../tests/compiler/test_kernel_abi_and_jit_intrinsics.scm), [`tests/compiler/test_kernel_abi_e2e.py`](../../../../tests/compiler/test_kernel_abi_e2e.py)（単体 5 モード + 5 モード/AOT ELF E2E 検証）
- [x] [`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md)（Workbench 外部化前後のバイナリサイズ・起動時間差分記録）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1151-add-kernel-abi-versioning-declarative-jit-intrinsics-and-full-library-decoupling`

1. **Step 1: カーネル ABI ＆ プリミティブ分類 SSOT (`lib/core/kernel_abi.scm`)**:
   - `*proteus-kernel-abi-version*`（`1`）、`proteus-kernel-abi-compatible?`、`*proteus-kernel-prim-classes*`（`'pure` / `'alloc-gc-safe` / `'unsafe-io-or-control`）、`proteus-kernel-prim-class` を定義する。
   - 静的呼び出しグラフ検証器 `proteus-verify-jit-hints`（サイクル検出・深度上限 CWE-674 ガード付き）と `*proteus-verified-jit-safe-syms*` を実装し、`unsafe`・未知シンボル・動的マクロを含む詐称ヒントを構造化診断付きでフェイルクローズ降格させる。
   - [`src/vm/ubc_cache.scm`](../../../../src/vm/ubc_cache.scm) の `ubc-compute-lib-cache-key-hex` に `*proteus-kernel-abi-version*` を組み込む。
2. **Step 2: ランタイム (`eval.scm`) ＆ AOT (`010_library.scm`) の `(proteus-abi ...)` / `(proteus-jit-hints ...)` 統合**:
   - [`lib/core/eval.scm`](../../../../lib/core/eval.scm) の `%eval-load-dynamic-library` および [`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm)（Pass 010）で `(proteus-abi <min> [<max>])` を検証し、非互換時は構造化エラーで拒否する。
   - `(proteus-jit-hints (safe <sym> ...))` 宣言を `proteus-verify-jit-hints` で静的検証し、証明された手続きのみ `*proteus-verified-jit-safe-syms*` へ登録して [`src/driver/compile_and_go.scm`](../../../../src/driver/compile_and_go.scm)（`%cng-tier1-safe-host-extern?`）および [`src/vm/bytecode_compiler.scm`](../../../../src/vm/bytecode_compiler.scm) と連携させる。
3. **Step 3: `PROTEUS_WORKBENCH_LIBS` の外部 `.sld` 分離（`#1149` パターン適用）**:
   - [`mk/build.mk`](../../../../mk/build.mk) に `PROTEUS_WORKBENCH_STATIC_SRCS` / `PROTEUS_WORKBENCH_STATIC_REG` / `build/gen_proteus_workbench_keep.scm`（`--mode=keep-fn`, `*proteus-workbench-static-embedded*`）を追加し、既定 `PROTEUS_STATIC_EMBED=0` ビルドから `$(PROTEUS_WORKBENCH_LIBS)` を除外する（`PROTEUS_STATIC_EMBED=1` 時は従来通り完全静的埋め込み）。
   - [`src/driver/jit.scm`](../../../../src/driver/jit.scm) のハードコード Workbench keep-list を `(proteus-workbench-static-keep-list)` 呼出へ置換し、[`src/driver/compile_and_go.scm`](../../../../src/driver/compile_and_go.scm) / [`src/driver/ucng_cache.scm`](../../../../src/driver/ucng_cache.scm) の built-in 判定を `*proteus-workbench-static-embedded*` でゲートする。
   - [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk) の `test_gen_lib_registry` および `test_proteus_workbench_libs` を更新し、ゼロ埋め込み `nm=0` および無再ビルド 5 モードホットリロードを自動検証する。
4. **Step 4: 境界監査ゲート `make verify_kernel_boundary` 新設**:
   - [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk) に `verify_kernel_boundary`（`verify_compiler_kernel_boundary` 依存）を追加し、カーネル層（`PROTEUS_KERNEL_LIBS` + `lib/core/kernel_abi.scm`）から Layer 1 / Large / Net / Workbench への逆依存 0 件と、既定 `PROTEUS_STATIC_EMBED=0` バイナリ（`bin/proteus`, `bin/proteus-vm`）の `nm` `tcp_serve_|http_serve_|wb_make_evaluator|wb_specialize|stage_verify_tower_collapse` = 0 を自動検証する。
5. **Step 5: 単体・セキュリティ・回帰テスト整備**:
   - `tests/compiler/test_kernel_abi_and_jit_intrinsics.scm` を追加し、ABI 互換/非互換（ランタイム 5 モード + AOT）、偽装 `safe` ヒント拒否（直接 `unsafe`、推移的 `unsafe`、未知シンボル、再帰サイクル）、正規安全手続の昇格許可を網羅検証する。
6. **Step 6: ベンチマーク比較 ＆ 全品質ゲート検証**:
   - Workbench 外部化前後のバイナリサイズ・起動時間を [`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md) へ記録し、全品質ゲートを通過させて完了とする（残余 `PROTEUS_LARGE_LIBS` 分割は後続 [Issue #1184](../../1184-modularize-proteus-interpreter-build-and-add-lib-profiles.md) へ引き継ぎ）。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `make verify_kernel_boundary`（コンパイラカーネル境界 + カーネルソース逆依存 0 + 既定ビルド `nm` `tcp_serve_|http_serve_|wb_make_evaluator|wb_specialize|stage_verify_tower_collapse` = 0）および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること。
- [x] カーネル ABI バージョン不一致の外部ライブラリがランタイム 5 モードおよび AOT Pass 010 で構造化エラーにより拒否され、`.ubc` キャッシュキーにも `*proteus-kernel-abi-version*` が反映されること。
- [x] 偽装 `safe` ヒント（直接・推移的 `unsafe`、未知シンボル、再帰サイクル）を含むテスト `.sld` が静的検証ゲートで確実に拒否・降格され、正規安全手続は Tier-1 昇格が効くことが `test_kernel_abi_and_jit_intrinsics` で PASS すること。
- [x] `PROTEUS_WORKBENCH_LIBS` 外部 `.sld` 分離（既定ビルド `nm=0`、無再ビルド 5 モードホットリロード、`PROTEUS_STATIC_EMBED=1` 互換）が `test_proteus_workbench_libs` で PASS すること。
- [x] 外部化前後の `bin/proteus`・`bin/proteus-vm` バイナリサイズおよび起動時間差分が [`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md) へ記録されていること。
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make verify_compiler_kernel_boundary`, `make verify_kernel_boundary`, `make check_scheme_no_diff`, `make test_gen_lib_registry`, `make test_proteus_workbench_libs`, `make test_proteus_net_libs`, `make test_lib_cache_and_split_aot`, `make test_library_search_path`, `make test_fast`, `make test_verify_regression`, `make test_r7rs_aot`（`923/923`）, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` がすべて PASS すること。

---

## 6. 検証結果 / Verification Results

- **完了日**: `2026-12-20`
- **ブランチ**: `feat/1151-add-kernel-abi-versioning-declarative-jit-intrinsics-and-full-library-decoupling`
- **主な実測結果**（詳細: [`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md)）:
  - バイナリサイズ（既定 `PROTEUS_STATIC_EMBED=0`）: `bin/proteus` `25,281,760 → 25,214,744 B`（**-67,016 B**）、`bin/proteus-vm` `8,873,584 → 8,816,184 B`（**-57,400 B**）、Net + Workbench シンボルともに **`0`**。
  - Workbench 起動時間（5 回中央値）: `cng` Cold `80.65 ms` → Warm **`22.62 ms`**（**3.57×** 高速化）、`vm` `4.56 / 7.30 ms`、`tiered` `7.00 / 9.28 ms`、`trace` `5.89 / 5.68 ms`、`eval` `5.94 / 5.83 ms`。
- **品質ゲート**:
  - `make verify_compiler_kernel_boundary verify_kernel_boundary`: **PASS**（逆依存 0、`nm zero-embed: bin/proteus=0, bin/proteus-vm=0`）。
  - `make test_kernel_abi_and_jit_intrinsics`: **PASS**（単体 5 モード + E2E `[1]` 6/6, `[2]` 12/12, `[3]` 4/4、`tiered` `promotions=1 dispatches=100 code-bytes=2711 Rejects: total=0`）。
  - `make test_gen_lib_registry`: **43/43 PASS** / `make test_proteus_workbench_libs`: **PASS**（5 モード + AOT + `nm=0` + ホットリロード `evaluator-hr-1151`）/ `make test_proteus_net_libs`: **PASS**（5 モード + AOT + 3 サーバ×5 モード + `nm=0` + ホットリロード `x-hr=1149`）。
  - `make test_lib_cache_and_split_aot`: **PASS**（`test_split_link` `-48.7%` 含む）/ `make test_library_search_path`: **PASS**（全 6 セクション + `PROTEUS_STATIC_EMBED=1 install`）/ `PROTEUS_STATIC_EMBED=1 vm` 互換 PASS（既定 `0` 復帰確認）。
  - `./bootstrap.sh`: **PASS**（`stage2-modular == stage3-modular`, SHA-256 `7c72a549f03be2ba2c29e78d4d8c790112cc783b3a9f88fee352d2a9959df9fb`, `bin/proteus-boot` 更新済み）。
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability check_scheme_no_diff`: 全 **PASS**（517 ファイル, 27 テスト, 168 `.sld` + 67 `.scm`, `0 diff` baseline=`7cdca65`）。
  - `make test_fast`: **PASS** / `make test_verify_regression`: **73/73 PASS** / `make test_r7rs_aot`: **923/923 PASS**（18.44s）+ `#1064` PASS / `make test_r7rs_jit_cng`: **923/923 × 4**（`bin/proteus` 6.82s, `bin/proteus-cng` 18.45s, `--no-jit` 8.20s, `bin/proteus-vm` 6.96s）+ `#1063` 4/4 **PASS**。
- **残余スコープの引き継ぎ**: `PROTEUS_LARGE_LIBS` のプロファイル別分割ビルドは後続 [Issue #1184](../../1184-modularize-proteus-interpreter-build-and-add-lib-profiles.md) にて対応する。
