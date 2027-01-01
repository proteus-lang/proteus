---
ID: 1437
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] 個別 AOT 検証・生成ツール群（14 本）の `bin/proteus --mode=cng --cng-whole-module --ucng-cache` 統合 ＆ ビルド・リンク時間削減 (ID: 1437)

## 1. 概要 / Summary
Linux x86-64 ホストで `bin/proteus` が利用可能な環境において、現在個別の ELF AOT バイナリとしてコンパイル・リンクしている検証・生成ツール群 14 本を、`bin/proteus --mode=cng --cng-whole-module --ucng-cache build/ucng_cache` 実行へ統合する。これにより個別 AOT ツールのビルド・リンク時間を削減しつつ、AOT バイナリの 85〜90% の実行速度（`gosh` 比 6〜11 倍速）と燃料上限（fuel limit）非超過を両立する。

### 対象 14 ツール
1. `lint_sexpr`
2. `verify_module_headers`
3. `verify_r7rs_traceability`
4. `gen_lib_registry`
5. `gen_stdlib_bundle`
6. `verify_markdown_links`
7. `verify_public_claims`
8. `verify_pages_site`
9. `gen_playground_r7rs_samples`
10. `verify_wasm_stubs_parity`
11. `verify_backend_opcode_conformance`
12. `verify_symtab_collisions`
13. `gen_interp_sbi`
14. `embed_c99_grammar`

※ ブートストラップ循環依存の回避および再リンク時間抑制のため、シード／本体 AOT コンパイラ（`bin/proteus-boot` / `build/proteus-modular`）と C99 コンパイラ（`bin/proteus-cc`）は独立 AOT バイナリとして維持する。また、`FULL_BOOTSTRAP=1` および非 x86-64 環境向けの AOT / 非 JIT フォールバックは維持する。

### 実測結果（Batch A〜D 完了後：`tests/compiler/test_cng_tools_consolidation.sh`）

| # | ツール | Cold (`.ucng` miss) | Warm (`.ucng` hit) | AOT (`build/*`) | 結果 |
|---:|---|---:|---:|---:|---|
| 1 | `lint_sexpr` | 98.5 ms | 18.7 ms | 1.0 ms | PASS |
| 2 | `verify_module_headers` | 67.8 ms | 18.4 ms | 0.9 ms | PASS |
| 3 | `verify_r7rs_traceability` | 118.1 ms | 90.2 ms | 73.2 ms | PASS |
| 4 | `gen_lib_registry` | 48.0 ms | 18.6 ms | 0.8 ms | PASS |
| 5 | `gen_stdlib_bundle` | 75.8 ms | 18.8 ms | 0.8 ms | PASS |
| 6 | `verify_markdown_links` | 324.5 ms | 298.0 ms | 203.1 ms | PASS |
| 7 | `verify_public_claims` | 684.0 ms | 594.6 ms | 445.1 ms | PASS |
| 8 | `verify_pages_site` | 252.2 ms | 107.9 ms | 81.5 ms | PASS |
| 9 | `gen_playground_r7rs_samples` | 58.7 ms | 18.0 ms | 0.9 ms | PASS |
| 10 | `verify_wasm_stubs_parity` | 117.4 ms | 95.9 ms | 47.9 ms | PASS |
| 11 | `verify_backend_opcode_conformance` | 293.5 ms | 263.5 ms | 240.7 ms | PASS |
| 12 | `verify_symtab_collisions` | 60.5 ms | 18.9 ms | 1.1 ms | PASS |
| 13 | `gen_interp_sbi` | 28.2 ms | 17.9 ms | 0.9 ms | PASS |
| 14 | `embed_c99_grammar` | 26.4 ms | 18.1 ms | 0.8 ms | PASS |

- `.ucng` キャッシュエントリ数: **14 件**（全 14 ツール 100% PASS）
- `pre-commit`（個別 AOT リンクなし）: cold **4,650 ms** / warm **2,802 ms**（全ゲート PASS）
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**
- `make test_verify_regression`: **73/73 PASS**
- `make test_proteus_build_orchestrator`: **6/6 グループ PASS**

---

## 2. 設計・アーキテクチャ / Architecture & Bootstrap Safety

### 2.1 `lib/core/json.scm` の JIT スラブ未解決シンボル解消
`make-parameter` で定義された `json-nesting-depth-limit` / `json-number-of-character-limit` を直接呼び出す箇所が whole-module CNG コンパイル時に `CWE-829: Unresolved external symbol in JIT slab` を引き起こしていた。
`%json-nesting-depth-limit` / `%json-number-of-character-limit` ヘルパー経由の呼び出しに変更することで、`parameterize` 互換性を保ちつつ `verify_public_claims` と `verify_pages_site` を完全解消した。

### 2.2 ブートストラップ循環依存の回避
`gen_interp_sbi`、`gen_lib_registry`、`gen_stdlib_bundle`、`lint_sexpr` はクリーンチェックアウト時に `bin/proteus` 自体をビルドするための前提ツールである。
そのため、`Makefile` では **`bin/proteus` をこれらのツールの Make 依存前提（prerequisite）に含めない**。

### 2.3 `PROTEUS_TOOLS_MODE ?= auto`（`auto` | `cng` | `aot`）
- `USE_CNG_TOOLS = 1` とする条件:
  - `HOST_NATIVE_X86_64 = 1`
  - `FULL_BOOTSTRAP != 1`
  - `PROTEUS_TOOLS_MODE != aot`
  - かつ、`$(wildcard bin/proteus)` が非空（または `PROTEUS_TOOLS_MODE = cng`）
- `USE_CNG_TOOLS = 1` の場合:
  - 各ツールの `*_DEP` は個別 AOT バイナリ（`build/<tool>`）ではなく、対応する `.scm` ソース群を指す。
  - 各ツールの `*_CMD` は `./bin/proteus --mode=cng --cng-whole-module --ucng-cache build/ucng_cache -l <core.scm>... <entry.scm>` を呼び出す。
  - `LINT_SEXPR_CHECK` も `$(LINT_SEXPR_CMD)` を優先使用する。
- フォールバック（`bin/proteus` 不在のクリーンチェックアウト、`FULL_BOOTSTRAP=1`、非 x86-64、`PROTEUS_TOOLS_MODE=aot`）:
  - 既存の `build/<tool>` AOT ルールまたは `$(RUN_PROTEUS_SCRIPT)` へ透過的にフォールバックする。

---

## 3. トレーサビリティ / Traceability
- 関連資料:
  - 前提 Issue: [1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md](1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md)
  - 関連 Issue: [1435-perf-optimize-precommit-aot-verifiers-wasm-stubs-and-sha256.md](1435-perf-optimize-precommit-aot-verifiers-wasm-stubs-and-sha256.md)
  - [Makefile](../../../../Makefile)
  - [mk/build.mk](../../../../mk/build.mk)
  - [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
  - [scripts/proteus_build_core.scm](../../../../scripts/proteus_build_core.scm)
  - [.githooks/pre-commit](../../../../.githooks/pre-commit)

---

## 4. 変更ファイル / Changed Files
- [x] [lib/core/json.scm](../../../../lib/core/json.scm)（`%json-nesting-depth-limit` / `%json-number-of-character-limit` ヘルパー導入）
- [x] [Makefile](../../../../Makefile)（`PROTEUS_TOOLS_MODE ?= auto`、`UCNG_TOOLS_CACHE ?= build/ucng_cache`、`USE_CNG_TOOLS`、14 ツールの `*_DEP` / `*_CMD`、`LINT_SEXPR_CHECK`）
- [x] [.githooks/pre-commit](../../../../.githooks/pre-commit)（Gate 2：CNG + `.ucng` 並列実行を優先し、不在時・`PROTEUS_TOOLS_MODE=aot` 時は AOT / Make へフォールバック）
- [x] [scripts/proteus_build_core.scm](../../../../scripts/proteus_build_core.scm)（`%pb-cng-tools-enabled?` / `%pb-tool-cmd` 追加、Gate 1/2 呼び出し統合）
- [x] [tests/compiler/test_cng_tools_consolidation.sh](../../../../tests/compiler/test_cng_tools_consolidation.sh)（新規 E2E テスト：14 ツール cold/warm + `PROTEUS_TOOLS_MODE` 切替 + `FULL_BOOTSTRAP=1` 安全性検証）

※ [mk/build.mk](../../../../mk/build.mk) および [scripts/build_manifest.sexp](../../../../scripts/build_manifest.sexp) の既存 AOT ビルドルールはフォールバック用に維持している。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] 全 14 ツールが `bin/proteus --mode=cng --cng-whole-module --ucng-cache build/ucng_cache`（cold miss / warm hit）で正常動作し、`PROTEUS_TOOLS_MODE=aot` フォールバックも PASS する。
- [x] クリーンチェックアウト（`bin/proteus` 不在時）でブートストラップ循環依存がゼロであり、`FULL_BOOTSTRAP=1` および非 x86-64 フォールバック経路が維持されている。
- [x] `bin/proteus-boot` / `build/proteus-modular` / `bin/proteus-cc` の独立 AOT 構成が維持されている。
- [x] 全 14 ツールの cold / warm / AOT 実行時間および `pre-commit` warm 実行時間が実測記録されている。
- [x] `bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`、`make test_verify_regression`、`make test_proteus_build_orchestrator`、および `tests/compiler/test_cng_tools_consolidation.sh` がすべて 100% PASS する。
