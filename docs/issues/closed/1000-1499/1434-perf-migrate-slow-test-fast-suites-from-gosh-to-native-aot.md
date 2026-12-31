---
ID: 1434
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-31
---

# [FEAT/ENH] Migrate Slow `test_fast` Suites from `gosh` to Native AOT and Parallelize (ID: 1434)

## 1. 概要 / Summary
`SKIP_STATIC_GATES=1 make test_fast` のクリティカルパスが、5 MB 超のコンパイラ/ドライバを `gosh`（Gauche インタプリタ）で毎回直列再パース・実行するシェルスクリプト群と、同一の `build/compiler_passes.scm` を繰り返しロードする `.scm` 単体テスト群に支配されていた。

本 Issue では、`test_fast` のシェルスクリプト E2E/差分ハーネスをネイティブ AOT バイナリ（`bin/proteus-cc`、`bin/proteus-boot` / `build/proteus-modular`）へ移行するとともに、鮮度ガード付きフォールバック・Make 並列化・`scripts/run_scheme_shard.scm` による CoW（Copy-on-Write）プリロード共有を導入し、**テストケース・アサーション削減ゼロ**および**偽陰性ゼロ**で `SKIP_STATIC_GATES=1 make test_fast` を **`10.53s`（目標 `< 15.0s`）** へ短縮した。

### 兄弟 Issue とのスコープ境界
- `#1435`（[1435-perf-optimize-precommit-aot-verifiers-wasm-stubs-and-sha256.md](../../1435-perf-optimize-precommit-aot-verifiers-wasm-stubs-and-sha256.md)）: `pre-commit` AOT 検証ツール群（`verify_wasm_stubs_parity`、`verify_sha256_core` 等）の高速化。
- `#1436`–`#1439`（[1436](../../1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md) / [1437](../../1437-consolidate-aot-verify-gen-tools-onto-proteus-cng-ucng-cache.md) / [1438](../../1438-route-short-lived-unit-tests-and-scripts-to-proteus-vm.md) / [1439](../../1439-pass015-pre-expanded-pure-r7rs-compiler-and-pass-tests-on-cng.md)）: `gosh` ベースの `.scm` 単体/パステストや検証ツールの `proteus-cng` `.ucng` キャッシュ / `proteus-vm` への長期移行。

---

## 2. トレーサビリティ / Traceability & 根本原因・セキュリティ/健全性要件

### 関連資料
- 対象テストハーネス:
  - [tests/c99/test_c99_pch_and_opt.sh](../../../../tests/c99/test_c99_pch_and_opt.sh)
  - [tests/c99/test_c99_e2e_hello.sh](../../../../tests/c99/test_c99_e2e_hello.sh)
  - [tests/runners/check_scheme_no_diff.sh](../../../../tests/runners/check_scheme_no_diff.sh)
  - [tests/compiler/test_check_scheme_no_diff.sh](../../../../tests/compiler/test_check_scheme_no_diff.sh)
  - [tests/compiler/test_in_memory_pipeline.sh](../../../../tests/compiler/test_in_memory_pipeline.sh)
  - [tests/compiler/test_quality_gates_parallel.sh](../../../../tests/compiler/test_quality_gates_parallel.sh)
  - [scripts/run_scheme_shard.scm](../../../../scripts/run_scheme_shard.scm)
- ビルド・テスト定義:
  - [mk/test_c99.mk](../../../../mk/test_c99.mk)
  - [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
  - [mk/test_suites.mk](../../../../mk/test_suites.mk)
- 関連 Issue:
  - [1430-perf-eliminate-redundant-full-rebuild-cascades-in-mk-build.md](1430-perf-eliminate-redundant-full-rebuild-cascades-in-mk-build.md)（モジュラー増分ビルド精密化）
  - [1433-perf-speedup-builtin-x86-assembler-linker-and-direct-emit-obj.md](1433-perf-speedup-builtin-x86-assembler-linker-and-direct-emit-obj.md)（内蔵 `--as` / `--ld` / 直接 `--emit-obj` 高速化）

### 健全性・セキュリティ不変条件
1. **エンジン別キャッシュ分離**: `gosh` とネイティブの交差比較による 5,678 行の偽陽性差分を防止するため、キャッシュディレクトリを `build/scheme_no_diff_cache/${BASE_SHA}_${ENGINE}/`（`native` / `gosh`）へ分離。
2. **偽陰性ゼロの 5 条件鮮度ガード**: `check_scheme_no_diff.sh` のネイティブ高速経路（`bin/proteus-boot` vs `build/proteus-modular`）は、オーバーライドなし・`BASE_REF == HEAD`・両バイナリ実行可能・`bin/proteus-boot` が最新コンパイラコミット以降・`build/proteus-modular` が全 `$(PASSES)` より新しい、の 5 条件がすべて成立する場合のみ有効化。
3. **C99 ドライバ鮮度保証とエスケープハッチ**: `HOST_NATIVE_X86_64=1` 時に `bin/proteus-cc` を Make 前提条件へ追加し、`env -u PROTEUS_GC_PROFILE` 付きで起動。`FORCE_GOSH=1` / `PROTEUS_CC_BIN=gosh` エスケープハッチを維持。
4. **CWE-22 / CWE-78 / CWE-377**: 負例テスト全保持、原子的キャッシュ置換（`.tmp_${name}_$$.s` → `mv -f`）、`--jobs` の整数検証・`[1, 8]` クランプ、子プロセス出力の `build/` 個別ログ隔離・テスト順決定論再生を徹底。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [tests/c99/test_c99_pch_and_opt.sh](../../../../tests/c99/test_c99_pch_and_opt.sh)
- [x] [tests/c99/test_c99_e2e_hello.sh](../../../../tests/c99/test_c99_e2e_hello.sh)
- [x] [tests/runners/check_scheme_no_diff.sh](../../../../tests/runners/check_scheme_no_diff.sh)
- [x] [tests/compiler/test_check_scheme_no_diff.sh](../../../../tests/compiler/test_check_scheme_no_diff.sh)（新規回帰テスト）
- [x] [scripts/run_scheme_shard.scm](../../../../scripts/run_scheme_shard.scm)
- [x] [mk/test_c99.mk](../../../../mk/test_c99.mk)
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [mk/test_suites.mk](../../../../mk/test_suites.mk)
- [x] [tests/compiler/test_quality_gates_parallel.sh](../../../../tests/compiler/test_quality_gates_parallel.sh)

※ `src/` および `lib/` の変更はゼロ（Staged Bootstrap Policy に従い 3-stage 再ブートストラップ不要）。

---

## 4. 実装内容 / Implementation Summary
Target Branch: `feat/1434-perf-migrate-test-fast-to-native-aot`

- **Batch A**: `test_c99_pch_and_opt.sh` と `test_c99_e2e_hello.sh` の `run_ucc()` を `bin/proteus-cc` 優先（`env -u PROTEUS_GC_PROFILE`、`FORCE_GOSH=1` / `PROTEUS_CC_BIN=gosh` エスケープハッチ付き）へ統一し、`test_c99_e2e_hello.sh` の 8 コンパイルグループをネイティブ並列サブシェルで実行。さらに `run_scheme_script()` の `USE_GOSH`/`FORCE_GOSH` デフォルト不整合を修正し、`mk/test_c99.mk` で `_unit` / `_sh` を分割。
- **Batch B**: `check_scheme_no_diff.sh` に `PROTEUS_NO_DIFF_ENGINE`（`auto|native|gosh`、不正値 fail-closed）、5 条件鮮度ガード、エンジン別キャッシュ分離（`${BASE_SHA}_native` / `${BASE_SHA}_gosh`）、および両エンジンでの並列実行を実装。新規 `tests/compiler/test_check_scheme_no_diff.sh`（14/14 PASS）および `test_check_scheme_no_diff` ターゲットを追加。
- **Batch C**: `scripts/run_scheme_shard.scm` に `--jobs N`（`[1, 8]` クランプ、`build/` 個別ログによる決定論的再生、厳密な終了コード検証）を追加。`mk/test_compiler.mk` で `test_passes` 並列分離と `test_in_memory_pipeline` の `build/proteus_stdlib.o` 依存欠落を修正。`mk/test_suites.mk` に `test_fast_c99_units` / `test_fast_scheme_units` CoW 並列シャードと `bin/proteus-cc` 前提条件を導入し、LPT 順の `TEST_FAST_CORE_TARGETS` へ再編成（テスト削除ゼロ）。`tests/compiler/test_quality_gates_parallel.sh` を同期更新（67/67 PASS）。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `SKIP_STATIC_GATES=1 make test_fast` がテスト・アサーション削減ゼロで **`< 15.0s`**（実測 **10.53s**）に短縮された。
- [x] `tests/c99/test_c99_pch_and_opt.sh` がネイティブ経路で **0.51s / 18/18 PASS**、`FORCE_GOSH=1` でも 18/18 PASS した。
- [x] `tests/c99/test_c99_e2e_hello.sh` がネイティブ経路で **0.34s / 14/14 PASS**、`FORCE_GOSH=1` でも 14/14 PASS した。
- [x] `tests/runners/check_scheme_no_diff.sh` がネイティブ経路で **0.14s / 0 diff (`engine=native`)**、並列 `gosh` フォールバック経路で **warm 5.51s / cold 7.06s / 0 diff (`engine=gosh`)** となり、`make test_check_scheme_no_diff` が **14/14 PASS** した。
- [x] 単独 `make -j4 test_c99_pch_opt`, `test_c99_e2e`, `test_passes`, `test_c99_int_lowering`, `test_in_memory_pipeline`, `test_runtime`, `test_scheme_shard_1` が 100% PASS した。
- [x] `scripts/run_scheme_shard.scm` が `lint_sexpr` 合格・`--jobs` クランプ 7/7 PASS・決定論的ログ再生検証済み。
- [x] `bash .githooks/pre-commit`、`make test_quality_gates_parallel`（67/67）、`make test_verify_regression`（73/73）、`make verify_md_links` が 100% PASS した。

---

## 6. 完了サマリー・実測結果 / Verification & Benchmark Results

| 対象 | Before (Post-#1433) | After (#1434) | 倍率・結果 |
| :--- | ---: | ---: | :--- |
| `tests/c99/test_c99_pch_and_opt.sh` | 38.61s (`gosh`) | **0.51s** (`bin/proteus-cc`) | **76.1×** (18/18 PASS, `no-PCH=91ms vs with-PCH=37ms`) |
| `tests/c99/test_c99_e2e_hello.sh` | 16.68s (`gosh`) | **0.34s** (`bin/proteus-cc` 8並列) | **48.9×** (14/14 PASS) |
| `check_scheme_no_diff.sh` (`native`) | 18.81s cold / 9.44s warm | **0.14s** (`engine=native`) | **68.4× vs warm** (0 diff) |
| `check_scheme_no_diff.sh` (`gosh` 並列) | 18.81s cold / 9.44s warm | **7.06s cold / 5.51s warm** (`engine=gosh`) | **2.66× cold / 1.71× warm** (0 diff) |
| `make -j4 test_c99_pch_opt` | 46.54s | **7.70s** | **6.04×** (28/28 + 18/18 PASS) |
| `make -j4 test_c99_e2e` | 22.39s | **5.73s** | **3.91×** (14/14 PASS) |
| `make -j4 test_passes` | 9.55s | **7.23s** | **1.32×** (`test_all_passes` + `test_passes_core` 並列) |
| `SKIP_STATIC_GATES=1 make test_fast` (`native`) | ~50–60s | **10.53s** | **目標 `< 15.0s` 達成** (全アサーション PASS) |
| `SKIP_STATIC_GATES=1 make test_fast` (`gosh` fallback) | ~50–60s | **21.83s** | 8 `gosh` プロセス競合下でも 2× 以上短縮・全 PASS |

### 品質ゲート結果
- `make test_check_scheme_no_diff`: **14/14 PASS**
- `make test_quality_gates_parallel`: **67/67 PASS**
- `FORCE_GOSH=1` (`test_c99_pch_and_opt.sh` 18/18, `test_c99_e2e_hello.sh` 14/14): **PASS**
- `build/lint_sexpr scripts/run_scheme_shard.scm`: **PASS**
- `bash .githooks/pre-commit`: **PASS**（792 ファイル S 式リント、`test_lint_dockerfile` 11/11、公開主張・Markdown `--require-tracked` 127 ファイル・Pages、残留 `ulisp` 0）
- `make test_verify_regression`: **73/73 PASS**
- `git diff -- src/ lib/`: 空（再ブートストラップ不要）
