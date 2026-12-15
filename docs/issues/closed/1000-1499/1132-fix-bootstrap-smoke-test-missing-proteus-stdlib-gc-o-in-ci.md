---
ID: 1132
種別: Fix
優先度: High
ステータス: Closed
完了日: 2026-12-15
---

# [FIX] CI `./bootstrap.sh` Stage 3 スモークテストでの `build/proteus_stdlib_gc.o` 欠落および関連テスト修正 (ID: 1132)

## 1. 概要 / Summary

GitHub Actions ワークフロー（`Proteus CI & Self-Hosting Gates` / Run `49529363015` Job `152489300685`）において、3 段階セルフホスティング不動点検証（`stage2-modular == stage3-modular` SHA-256 完全一致）の直後に実行される `=== Running Smoke Test on Stage 3 (Modular) Binary ===` が終了コード `1` で失敗していた問題を修正した。

### 根本原因
1. **クリーン CI 環境における `build/proteus_stdlib_gc.o` 未生成とエラー出力隠蔽**:
   - [Issue #1115](1115-harden-r7rs-port-io-dynamic-import-and-aot-gc-stdlib.md) 以降、[driver.scm](../../../../src/driver/driver.scm) の `find-proteus-stdlib-object-for-gc` は既定 GC モード（`gc-mode = 'all`）の `--target-elf` 実行時に `build/proteus_stdlib_gc.o` を必須とするようになった。
   - 一方、[bootstrap.sh](../../../../bootstrap.sh) の `verify_and_promote` は既定の `USE_BUILTIN_TOOLS=1` 下で `--target-elf` スモークテストを実行する際、`build/proteus_stdlib.o`（`(!gc none)`）しか生成されておらず `build/proteus_stdlib_gc.o` がクリーンな CI 環境に存在しないためコンパイル失敗となり、さらに `2>/dev/null` によりエラー理由がログに出力されていなかった。
2. **Makefile `--target-elf` テスト群および `test_pure_bootstrap.sh` の前提欠落**:
   - [test_compiler.mk](../../../../mk/test_compiler.mk) の `test_differential_elf` / `test_onestep_compile` / `test_dwarf_debug` / `test_cli_diagnostics`、[test_suites.mk](../../../../mk/test_suites.mk) の `TEST_PREBUILD_TARGETS`、および [test_pure_bootstrap.sh](../../../../tests/compiler/test_pure_bootstrap.sh) に `build/proteus_stdlib_gc.o` 依存が未指定だった。
3. **検証時に判明した関連テスト回帰（#1115 / #1120 起因）**:
   - [test_cli_diagnostics.sh](../../../../tests/compiler/test_cli_diagnostics.sh) の `Test 1c` が、`--target-elf` で `set-allow-extern-symbols! #t` が有効化された後の実出力 `proteus --ld: error [C99-LNK-001]: undefined reference to \`proteus_fn_print\`` ではなく旧 `Unbound variable in LIR: print` のみを期待していた。
   - [test_c.sh](../../../../tests/runners/test_c.sh) の `parameter` / `dynamic-wind` 経路（62 行目）に、[Issue #1120](1120-implement-srfi-18-m1-green-threads-and-task-local-dynamic-state.md) で [parameter.scm](../../../../lib/core/parameter.scm) が参照するようになった `assq` / `reverse` 用の `(include "lib/core/list.scm")` が不足しており、`make test_c` が失敗していた。

---

## 2. 影響範囲と修正内容 / Scope and Changes

- [x] [bootstrap.sh](../../../../bootstrap.sh): `verify_and_promote` 内の `--target-elf` スモークテスト分岐で、実行前に `$final_compiler` を用いて `build/proteus_stdlib_gc.o` をビルドする処理を追加（`--pure` 9 ツール隔離環境および任意カレントディレクトリ対応）。また、`2>/dev/null` を廃止して失敗時に stderr を明示出力するよう改善。
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk) ＆ [mk/test_suites.mk](../../../../mk/test_suites.mk): `test_differential_elf` / `test_onestep_compile` / `test_dwarf_debug` / `test_cli_diagnostics` および `TEST_PREBUILD_TARGETS` に `build/proteus_stdlib_gc.o` 依存を追加。
- [x] [tests/compiler/test_pure_bootstrap.sh](../../../../tests/compiler/test_pure_bootstrap.sh): Step 2 前に 9 ツール隔離下で `build/proteus_stdlib_gc.o` を確保し、Step 6 の `./bootstrap.sh --pure` 前に `build/proteus_stdlib_gc.{s,o}` を削除してクリーン再生成を回帰検証する構成へ更新。
- [x] [tests/compiler/test_cli_diagnostics.sh](../../../../tests/compiler/test_cli_diagnostics.sh): `Test 1c` のエラー診断正規表現を `(Unbound variable in LIR: print|undefined reference to .*proteus_fn_print)` へ更新。
- [x] [tests/runners/test_c.sh](../../../../tests/runners/test_c.sh): `parameter` / `dynamic-wind` 分岐（62 行目）に `(include "lib/core/list.scm")` を追加。

---

## 3. 検証結果 / Verification Results

- **クリーン環境再現 `./bootstrap.sh`**（`build/proteus_stdlib_gc.{s,o}` ＆ `build/stdlib_gc_input.scm` 削除後に実行）: **PASS**
  - Stage 0a/0b/0c・Stage 1〜3 ビット一致不動点（`stage2-modular == stage3-modular` SHA-256: `51cf9fee5b301875cb074bdb3e4473721fba01e171f0c1a0e027b9f4aebe8fed`）・`build/proteus_stdlib_gc.o` 生成・Stage 3 スモークテスト（`output: 42`）全通過。
- **CI ワークフロー全ゲート（`.github/workflows/ci.yml` 相当）**: **ALL PASS**
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability check_scheme_no_diff`: PASS（`lint_sexpr` 403/403、`check_scheme_no_diff` 0 差分）
  - `bash .githooks/pre-commit`: PASS
  - `make -j4 jit cng vm` ＆ CLI 動作確認（`proteus`, `proteus-cng`, `proteus-vm` 各 `--version` および `(+ 20 22) => 42`）: PASS
  - `make test_passes test_r7rs_bytevector_ports test_pass_split_planes test_pass_check_affine test_pass_fbip test_pass_inline_hotpath test_pass_inject_safepoints test_bytecode_vm test_call_cc test_lir test_backend test_axiom_kernel test_workbench_cogen`: ALL PASS
  - `make test_c`: **143/143 PASS**（GCC `-Werror` 警告 0 件）
- **関連追加検証**:
  - `make test_cli_diagnostics`（`build/proteus_stdlib_gc.{s,o}` 削除後から自動生成込み）: **12/12 PASS**
  - `make test_differential_elf`: **13/13 PASS**
  - `make test_bootstrap_diagnostics`: **48/48 PASS**
  - `PROTEUS_COMPILER=build/proteus-modular bash tests/compiler/test_onestep_compile.sh`: **11/11 PASS**
