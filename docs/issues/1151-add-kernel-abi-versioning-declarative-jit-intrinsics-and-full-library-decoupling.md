---
ID: 1151
種別: Feature
優先度: Medium
ステータス: Open (In Progress)
---

# [FEAT/ENH] 段階 4: カーネル層 ABI バージョニング・宣言的 JIT 昇格契約（intrinsic 方式）および残余外部ライブラリの段階的分離 (ID: 1151)

## 1. 概要 / Summary

完了済みの [Issue #1182](closed/1000-1499/1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)（コンパイラ向け最小カーネル `PROTEUS_KERNEL_LIBS` 16 ファイル分離 ＆ `make verify_compiler_kernel_boundary`）および [Issue #1147](closed/1000-1499/1147-unify-builtin-library-registry-ssot-from-sld.md)〜[Issue #1150](closed/1000-1499/1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md) で確立した外部 `.sld`＋キャッシュ基盤を処理系全体へ拡張するため、以下を実施する：
1. **カーネル層 vs ライブラリ層の厳格な境界監査の拡張**: `#1182` のコンパイラ境界をランタイムカーネル全体へ拡張し、`make verify_kernel_boundary` で非巡回 DAG（カーネル層 → 外部ライブラリ層参照 0 件）と外部化済み Net/Workbench シンボルのゼロ埋め込みを恒久保証する。
2. **バージョン付きカーネルプリミティブ ABI**: カーネル層がライブラリ層へ提供するプリミティブ（`sys-*`, `%*`）とバージョン定数（`*proteus-kernel-abi-version*`）を `lib/core/kernel_abi.scm` に単一定義し、非互換な外部ライブラリ読み込みをロード時に構造化エラーで拒否する。
3. **宣言的 JIT 昇格契約（静的検証付き HotSpot intrinsic 方式）**: 現在 [`src/vm/bytecode_compiler.scm`](../../src/vm/bytecode_compiler.scm#L608)（`*vm-tier1-alloc-prims*`）および [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm#L1434-L1463)（`*cng-tier1-unsafe-host-externs*` / `%cng-tier1-safe-host-extern?`）でハードコードされている昇格許可・隔離判定を、`.sld` 側の宣言＋静的呼び出しグラフ検証ゲートへ統合する。
4. **`PROTEUS_WORKBENCH_LIBS` の外部 `.sld` 分離（`#1149` 実証パターン適用）**: `PROTEUS_WORKBENCH_LIBS`（`stage`, `frame`, `workbench`）を既定 `PROTEUS_STATIC_EMBED=0` ビルドから外部 `.sld` 分離する。残余 `PROTEUS_LARGE_LIBS` のプロファイル別分割ビルドは後続の [Issue #1184](1184-modularize-proteus-interpreter-build-and-add-lib-profiles.md) と明確に役割分担する。

### 事前調査で判明した必須設計ポイント（4 件）
1. **`lib/core/kernel_abi.scm` 新設（SSOT バージョン ＆ プリミティブ分類表）**: `*proteus-kernel-abi-version*`（初期値 `1`）、`proteus-kernel-abi-compatible?`、および `*proteus-kernel-prim-classes*`（`'pure` / `'alloc-gc-safe` / `'unsafe-io-or-control`）を単一定義し、[`src/vm/bytecode_compiler.scm`](../../src/vm/bytecode_compiler.scm#L608)（`*vm-tier1-alloc-prims*`）および [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm#L1434)（`*cng-tier1-unsafe-host-externs*`）と整合させる。さらに [`src/vm/ubc_cache.scm`](../../src/vm/ubc_cache.scm) のキャッシュキーへ `*proteus-kernel-abi-version*` を組み込み、ABI 更新時の自動無効化を保証する。
2. **`.sld` `(proteus-abi <min> [<max>])` 宣言のランタイム ＆ AOT 両側検証**: [`lib/core/eval.scm`](../../lib/core/eval.scm)（`%eval-load-dynamic-library`）および [`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm)（Pass 010）の双方で `(proteus-abi ...)` を検証し、非互換時はライブラリ名・要求範囲・ホストバージョンを含む構造化エラーでフェイルクローズ拒否する。
3. **静的呼び出しグラフ検証付き `(proteus-jit-hints (safe <fn> ...))` ゲート**: `.sld` 内の `(proteus-jit-hints ...)` をそのまま信用せず、同一ライブラリ内の定義から推移的呼び出しグラフを静的解析（サイクル・深度上限ガード CWE-674 付き）し、全推移的呼び出し先が `pure` / `alloc-gc-safe` / 検証済み安全手続のみである場合のみ `*proteus-verified-jit-safe-syms*` へ登録する。`unsafe-io-or-control`・未知シンボル・動的マクロを含む偽装ヒントは診断付きで `unsafe` へフェイルクローズ降格する。
4. **`PROTEUS_WORKBENCH_LIBS` 分離 ＆ `make verify_kernel_boundary`**: 旧 `src/driver/proteus_workbench_libs.scm` は [Issue #1147](closed/1000-1499/1147-unify-builtin-library-registry-ssot-from-sld.md) で廃止済み。`#1149` の `PROTEUS_NET_STATIC_*` と同一構造で `PROTEUS_WORKBENCH_STATIC_SRCS` / `PROTEUS_WORKBENCH_STATIC_REG` / `build/gen_proteus_workbench_keep.scm`（`--mode=keep-fn`, `*proteus-workbench-static-embedded*`）を [`mk/build.mk`](../../mk/build.mk) へ導入し、既定 `PROTEUS_STATIC_EMBED=0` ビルドから `wb_*` / `stage_*` をゼロ埋め込み化する（`PROTEUS_STATIC_EMBED=1` 互換維持）。また `#1182` の `verify_compiler_kernel_boundary` を拡張した `make verify_kernel_boundary` を新設し、カーネル層（`PROTEUS_KERNEL_LIBS` + `kernel_abi.scm`）からの逆依存 0 件および外部化済み Net/Workbench シンボルのゼロ埋め込みを CI ゲート化する。

---

## 2. トレーサビリティ ＆ セキュリティ評価 / Traceability & Security

- 関連資料:
  - [DSN-33-43: Futamura Projection Scheme インタプリタ合成](../designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md)
  - [Issue #1124: Tier-1 JIT 昇格拡大 (Closed)](closed/1000-1499/1124-expand-tiered-jit-tier1-promotion-for-bytevector-string-and-srfi.md)
  - [Issue #1147: 段階 1 `.sld` SSOT 登録表自動生成 (Closed)](closed/1000-1499/1147-unify-builtin-library-registry-ssot-from-sld.md)
  - [Issue #1148: 段階 2a 探索パス・CWE-22・frozen-modules 基盤 (Closed)](closed/1000-1499/1148-add-library-search-path-cwe22-and-frozen-modules-controls.md)
  - [Issue #1149: 段階 2b `(proteus net ...)` 外部 `.sld` 分離 (Closed)](closed/1000-1499/1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)
  - [Issue #1150: 段階 3 ライブラリ単位 `.ubc`/`.ucng` キャッシュ ＆ 分割 `.o` リンク (Closed)](closed/1000-1499/1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)
  - [Issue #1182: `PROTEUS_STD_LIBS` 最小カーネル層 2 層分割 (Closed)](closed/1000-1499/1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)
  - [Issue #1184: `bin/proteus` モジュラー分割ビルド化 ＆ プロファイル導入 (後続)](1184-modularize-proteus-interpreter-build-and-add-lib-profiles.md)
  - [benchmarks/BASELINE.md](../../benchmarks/BASELINE.md)

### 脅威分析・セキュリティ要件

- **偽装 JIT 昇格ヒント（メモリ破壊・燃料迂回リスク / CWE-20・CWE-674）**: 外部 `.sld` が `(proteus-jit-hints (safe foo))` と宣言しても無条件に信頼しない。静的呼び出しグラフ検証（再帰サイクル検出＋深度上限ガード付き）により、`foo` が推移的にカーネルの `pure` / `alloc-gc-safe` プリミティブおよび検証済み安全手続のみを呼ぶこと（`sys-accept`, `call/cc`, `eval`, `green-wait-*`, `process-fork` 等の `unsafe-io-or-control` や未知シンボル・動的マクロが 0 件）を証明できなければ、ヒントを拒否して `unsafe` にフェイルクローズ降格する。
- **ABI バージョン不一致（未定義動作・クラッシュ / CWE-829）**: `.sld` の `(proteus-abi <min> [<max>])` がホストの `*proteus-kernel-abi-version*` と非互換な場合、ランタイム（`eval.scm`）および AOT（`010_library.scm`）双方でライブラリ名・要求範囲・ホストバージョンを明示した構造化エラーによりフェイルクローズ拒否する。さらに `.ubc` キャッシュキーへ `*proteus-kernel-abi-version*` を含め、ABI 更新時の古いキャッシュ再利用を防止する。
- **カーネル境界ドリフト**: `make verify_kernel_boundary`（`#1182` の `verify_compiler_kernel_boundary` 拡張）で、カーネル層から Layer 1 / Large / Net / Workbench への逆依存 0 件および既定ビルドにおける Net/Workbench シンボルゼロ埋め込みを CI で自動遮断する。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/kernel_abi.scm`（新規：`*proteus-kernel-abi-version*`、`proteus-kernel-abi-compatible?`、プリミティブ分類表 `*proteus-kernel-prim-classes*`、`proteus-verify-jit-hints` 静的検証ゲートの SSOT）
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm), [`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm)（`.sld` の `(proteus-abi <min> [<max>])` 検証、`(proteus-jit-hints ...)` パース＆検証登録）
- [ ] [`src/vm/bytecode_compiler.scm`](../../src/vm/bytecode_compiler.scm), [`src/vm/ubc_cache.scm`](../../src/vm/ubc_cache.scm)（`*vm-tier1-alloc-prims*` と `kernel_abi.scm` 統合、`.ubc` キャッシュキーへの `*proteus-kernel-abi-version*` 編入）
- [ ] [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm), [`src/driver/jit.scm`](../../src/driver/jit.scm), [`src/driver/ucng_cache.scm`](../../src/driver/ucng_cache.scm)（`%cng-tier1-safe-host-extern?` の宣言的契約＋検証済み集合連携、`proteus-workbench-static-keep-list` 分離、`.ucng` 依存・ABI 整合）
- [ ] [`mk/sources.mk`](../../mk/sources.mk), [`mk/build.mk`](../../mk/build.mk), [`mk/test_compiler.mk`](../../mk/test_compiler.mk), [`Makefile`](../../Makefile)（`PROTEUS_WORKBENCH_STATIC_*` / `build/gen_proteus_workbench_keep.scm` 分岐、`verify_kernel_boundary` ターゲット追加、`lib/core/kernel_abi.scm` 編入）
- [ ] [`tests/compiler/test_gen_lib_registry.scm`](../../tests/compiler/test_gen_lib_registry.scm), `tests/compiler/test_kernel_abi_and_jit_intrinsics.scm`（新規：ABI 不一致拒否［ランタイム 5 モード＋AOT］、偽装 `safe` ヒントの静的拒否・降格、正規安全手続の Tier-1 昇格、`verify_kernel_boundary` 検証）
- [ ] [`benchmarks/BASELINE.md`](../../benchmarks/BASELINE.md)（Workbench 外部化前後のバイナリサイズ・起動時間差分記録）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1151-add-kernel-abi-versioning-declarative-jit-intrinsics-and-full-library-decoupling`

1. **Step 1: カーネル ABI ＆ プリミティブ分類 SSOT (`lib/core/kernel_abi.scm`)**:
   - `*proteus-kernel-abi-version*`（`1`）、`proteus-kernel-abi-compatible?`、`*proteus-kernel-prim-classes*`（`'pure` / `'alloc-gc-safe` / `'unsafe-io-or-control`）、`proteus-kernel-prim-class` を定義する。
   - 静的呼び出しグラフ検証器 `proteus-verify-jit-hints`（サイクル検出・深度上限 CWE-674 ガード付き）と `*proteus-verified-jit-safe-syms*` を実装し、`unsafe`・未知シンボル・動的マクロを含む詐称ヒントを構造化診断付きでフェイルクローズ降格させる。
   - [`src/vm/ubc_cache.scm`](../../src/vm/ubc_cache.scm) の `ubc-compute-lib-cache-key-hex` に `*proteus-kernel-abi-version*` を組み込む。
2. **Step 2: ランタイム (`eval.scm`) ＆ AOT (`010_library.scm`) の `(proteus-abi ...)` / `(proteus-jit-hints ...)` 統合**:
   - [`lib/core/eval.scm`](../../lib/core/eval.scm) の `%eval-load-dynamic-library` および [`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm)（Pass 010）で `(proteus-abi <min> [<max>])` を検証し、非互換時は構造化エラーで拒否する。
   - `(proteus-jit-hints (safe <sym> ...))` 宣言を `proteus-verify-jit-hints` で静的検証し、証明された手続きのみ `*proteus-verified-jit-safe-syms*` へ登録して [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm)（`%cng-tier1-safe-host-extern?`）および [`src/vm/bytecode_compiler.scm`](../../src/vm/bytecode_compiler.scm) と連携させる。
3. **Step 3: `PROTEUS_WORKBENCH_LIBS` の外部 `.sld` 分離（`#1149` パターン適用）**:
   - [`mk/build.mk`](../../mk/build.mk) に `PROTEUS_WORKBENCH_STATIC_SRCS` / `PROTEUS_WORKBENCH_STATIC_REG` / `build/gen_proteus_workbench_keep.scm`（`--mode=keep-fn`, `*proteus-workbench-static-embedded*`）を追加し、既定 `PROTEUS_STATIC_EMBED=0` ビルドから `$(PROTEUS_WORKBENCH_LIBS)` を除外する（`PROTEUS_STATIC_EMBED=1` 時は従来通り完全静的埋め込み）。
   - [`src/driver/jit.scm`](../../src/driver/jit.scm) のハードコード Workbench keep-list を `(proteus-workbench-static-keep-list)` 呼出へ置換し、[`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm) / [`src/driver/ucng_cache.scm`](../../src/driver/ucng_cache.scm) の built-in 判定を `*proteus-workbench-static-embedded*` でゲートする。
   - [`mk/test_compiler.mk`](../../mk/test_compiler.mk) の `test_gen_lib_registry` および `test_proteus_workbench_libs` を更新し、ゼロ埋め込み `nm=0` および無再ビルド 5 モードホットリロードを自動検証する。
4. **Step 4: 境界監査ゲート `make verify_kernel_boundary` 新設**:
   - [`mk/test_compiler.mk`](../../mk/test_compiler.mk) に `verify_kernel_boundary`（`verify_compiler_kernel_boundary` 依存）を追加し、カーネル層（`PROTEUS_KERNEL_LIBS` + `lib/core/kernel_abi.scm`）から Layer 1 / Large / Net / Workbench への逆依存 0 件と、既定 `PROTEUS_STATIC_EMBED=0` バイナリ（`bin/proteus`, `bin/proteus-vm`）の `nm` `tcp_serve_|http_serve_|wb_make_evaluator|wb_specialize|stage_verify_tower_collapse` = 0 を自動検証する。
5. **Step 5: 単体・セキュリティ・回帰テスト整備**:
   - `tests/compiler/test_kernel_abi_and_jit_intrinsics.scm` を追加し、ABI 互換/非互換（ランタイム 5 モード + AOT）、偽装 `safe` ヒント拒否（直接 `unsafe`、推移的 `unsafe`、未知シンボル、再帰サイクル）、正規安全手続の昇格許可を網羅検証する。
6. **Step 6: ベンチマーク比較 ＆ 全品質ゲート検証**:
   - Workbench 外部化前後のバイナリサイズ・起動時間を [`benchmarks/BASELINE.md`](../../benchmarks/BASELINE.md) へ記録し、全品質ゲートを通過させて完了とする（残余 `PROTEUS_LARGE_LIBS` 分割は後続 [Issue #1184](1184-modularize-proteus-interpreter-build-and-add-lib-profiles.md) へ引き継ぎ）。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `make verify_kernel_boundary`（コンパイラカーネル境界 + カーネルソース逆依存 0 + 既定ビルド `nm` `tcp_serve_|http_serve_|wb_make_evaluator|wb_specialize|stage_verify_tower_collapse` = 0）および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること。
- [ ] カーネル ABI バージョン不一致の外部ライブラリがランタイム 5 モードおよび AOT Pass 010 で構造化エラーにより拒否され、`.ubc` キャッシュキーにも `*proteus-kernel-abi-version*` が反映されること。
- [ ] 偽装 `safe` ヒント（直接・推移的 `unsafe`、未知シンボル、再帰サイクル）を含むテスト `.sld` が静的検証ゲートで確実に拒否・降格され、正規安全手続は Tier-1 昇格が効くことが `test_kernel_abi_and_jit_intrinsics` で PASS すること。
- [ ] `PROTEUS_WORKBENCH_LIBS` 外部 `.sld` 分離（既定ビルド `nm=0`、無再ビルド 5 モードホットリロード、`PROTEUS_STATIC_EMBED=1` 互換）が `test_proteus_workbench_libs` で PASS すること。
- [ ] 外部化前後の `bin/proteus`・`bin/proteus-vm` バイナリサイズおよび起動時間差分が [`benchmarks/BASELINE.md`](../../benchmarks/BASELINE.md) へ記録されていること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make verify_compiler_kernel_boundary`, `make verify_kernel_boundary`, `make check_scheme_no_diff`, `make test_gen_lib_registry`, `make test_proteus_workbench_libs`, `make test_proteus_net_libs`, `make test_lib_cache_and_split_aot`, `make test_library_search_path`, `make test_fast`, `make test_verify_regression`, `make test_r7rs_aot`（`923/923`）, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` がすべて PASS すること。
