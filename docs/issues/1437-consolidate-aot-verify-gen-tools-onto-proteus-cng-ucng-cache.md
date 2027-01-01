---
ID: 1437
種別: Feature
優先度: High
ステータス: Open (New)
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

※ ブートストラップ循環依存の回避および再リンク時間抑制のため、シード／本体 AOT コンパイラ（`bin/proteus-boot` / `bin/proteus-modular`）と C99 コンパイラ（`bin/proteus-cc`）は独立 AOT バイナリとして維持する。また、`FULL_BOOTSTRAP=1` および非 x86-64 環境向けの AOT / 非 JIT フォールバックは維持する。

### 実測ベースライン（中央値）

| ワークロード | `gosh` | `bin/proteus` (tiered) | `bin/proteus --mode=cng --cng-whole-module` | 同左 ＋ `.ucng` キャッシュ済 | 個別 AOT (`build/*`) |
|---|---:|---:|---:|---:|---:|
| `verify_markdown_links` (121 md) | 3,262.7 ms | 3,406.1 ms | 437.5 ms (7.5x) | **296.1 ms** (11.0x) | 258.8 ms (12.6x) |
| `lint_sexpr` (`src/**/*.scm` 294 件) | 5,704.7 ms | fuel 超過で失敗 | `.ucng` 生成 109.9 ms | **1,000.9 ms** (5.7x) | 854.7 ms (6.7x) |

※ `.ucng` スラブ生成所要時間は `verify_markdown_links` 186.7 ms、`lint_sexpr` 109.9 ms。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - 前提 Issue: [closed/1000-1499/1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md](closed/1000-1499/1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md)
  - 関連 Issue: [closed/1000-1499/1435-perf-optimize-precommit-aot-verifiers-wasm-stubs-and-sha256.md](closed/1000-1499/1435-perf-optimize-precommit-aot-verifiers-wasm-stubs-and-sha256.md)
  - [Makefile](../../Makefile)
  - [mk/build.mk](../../mk/build.mk)
  - [scripts/proteus_build_core.scm](../../scripts/proteus_build_core.scm)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [Makefile](../../Makefile)
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [scripts/proteus_build_core.scm](../../scripts/proteus_build_core.scm)
- [ ] [scripts/build_manifest.sexp](../../scripts/build_manifest.sexp)
- [ ] [.githooks/pre-commit](../../.githooks/pre-commit)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1437-consolidate-tools-onto-proteus-cng-ucng-cache`

1. Issue #1436 完了後、`polish-issue` にて 14 ツールの切替方針・キャッシュディレクトリ（`build/ucng_cache`）・フォールバック条件（`FULL_BOOTSTRAP=1` / 非 x86-64 / `bin/proteus` 不在時）を精査する。
2. `Makefile`・`mk/build.mk`・`scripts/proteus_build_core.scm`・`.githooks/pre-commit` のツール呼び出しコマンドを `--mode=cng --cng-whole-module --ucng-cache build/ucng_cache` 経由へ統合し、ビルド・実行時間を計測比較する。
3. シード／本体コンパイラ（`bin/proteus-boot` / `bin/proteus-modular`）と `bin/proteus-cc` は独立 AOT バイナリのまま維持する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `polish-issue` で確定した対象 14 ツールが `bin/proteus --mode=cng --cng-whole-module --ucng-cache build/ucng_cache` で正常動作し、実測（初回ビルド＋キャッシュヒット実行時間）が記録される。
- [ ] `FULL_BOOTSTRAP=1` および非 x86-64 フォールバック経路が維持されている。
- [ ] `bin/proteus-boot` / `bin/proteus-modular` / `bin/proteus-cc` の独立 AOT 構成が維持され、`pre-commit`・`test_fast`・`test_verify_regression` が PASS する。
