---
ID: 1181
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-20
---

# [BUG] macOS ARM64 CI（`test_c_clang`）で Linux x86-64 版 `bin/proteus-boot` を実行し Exit 126 で失敗する問題の修正 (ID: 1181)

## 1. 事象と原因 / Symptom & Root Cause

GitHub Actions `os_matrix.yml`（`C99 Backend (macos-latest - clang)`）の `make test_c_clang` において、以下のエラーで失敗していた。

```
=== Compiling AOT S-Expression Linter (build/lint_sexpr) ===
./bin/proteus-boot: ./bin/proteus-boot: cannot execute binary file
make: *** [build/lint_sexpr.s] Error 126
```

- **原因**: リポジトリ内の `bin/proteus-boot`（および `bin/proteus`）は Linux x86-64 静的 ELF バイナリであるにもかかわらず、[`Makefile`](../../../../Makefile) は `test -x bin/proteus-boot` のみでネイティブ実行可否を判定していた。そのため macOS ARM64 上でも `USE_NATIVE_BOOT = 1` と判定され、`build/compiler_passes.scm` の依存先 `build/lint_sexpr` を `bin/proteus-boot` でコンパイルしようとして `cannot execute binary file`（Exit 126）が発生した。

## 2. 修正内容 / Fix

- [`Makefile`](../../../../Makefile):
  - `HOST_OS ?= $(shell uname -s)`、`HOST_ARCH ?= $(shell uname -m)` および `Linux-x86_64` の場合のみ `1` となる `HOST_NATIVE_X86_64` を導入。
  - `RUN_PROTEUS_SCRIPT`、`PROTEUS_COMPILER` / `COMPILER_DEP` / `USE_NATIVE_BOOT`、`LINT_SEXPR_CHECK` を `HOST_NATIVE_X86_64 = 1` でガードし、非 Linux x86-64 環境では `$(RUN_SCHEME)`（`gosh` 等）へフォールバックするよう修正。
  - 重複していた `VERIFY_R7RS_TRACEABILITY_DEP` / `VERIFY_R7RS_TRACEABILITY_CMD` 定義を整理統合。
- [`mk/build.mk`](../../../../mk/build.mk):
  - `ASSEMBLE_S_TO_O`、`COMPILE_SCM_TO_S`、および `build/verify_r7rs_traceability` の `$(PROTEUS_BOOT)` 呼び出しを `HOST_NATIVE_X86_64 = 1` でガード。
- [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk):
  - `test_lint_sexpr` 内の `./build/lint_sexpr` 実行を `HOST_NATIVE_X86_64 = 1` でガード。

## 3. 検証結果 / Verification Results

| 検証項目 | コマンド | 結果 |
| :--- | :--- | :--- |
| macOS ARM64 模擬（`test_c_clang`） | `rm -f build/compiler_passes.scm build/lint_sexpr build/lint_sexpr.s && make HOST_OS=Darwin HOST_ARCH=arm64 test_c_clang` | PASS（`bin/proteus-boot` 未実行、`gosh` で 98 ファイル lint 済、`test_c_clang` 19/19 PASS） |
| macOS ARM64 模擬（`test_lint_sexpr`） | `make HOST_OS=Darwin HOST_ARCH=arm64 test_lint_sexpr` | PASS（27/27） |
| Linux x86-64 ネイティブ確認 | `make lint_sexpr test_lint_sexpr verify_zero_gauche test_r7rs_traceability test_c_clang` | PASS（AOT `build/lint_sexpr` 512 ファイル、単体 27/27、168 `.sld` + 66 `.scm`、`test_c_clang` 19/19） |
| Pre-commit フック | `bash .githooks/pre-commit` | PASS |
