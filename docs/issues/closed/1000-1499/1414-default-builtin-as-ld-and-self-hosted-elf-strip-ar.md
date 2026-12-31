---
ID: 1414
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-31
---

# [FEAT/ENH] mk/build.mk の内蔵 --as / --ld 既定化 ＆ 自前 ELF strip・ar アーカイバ実装による脱 GNU binutils (ID: 1414)

## 1. 概要 / Summary
`bootstrap.sh --pure-tools` では既に内蔵 x86-64 アセンブラ（`144a_x86_assembler.scm`）と ELF64 静的リンカ（`144_backend_x86_elf.scm` / `elf64_builder.scm`）を用いて GNU `as` / `ld` なしでブートストラップ可能になっていたが、通常ビルドの `mk/build.mk` / `Makefile` / `mk/bootstrap.mk` では直書き `$(AS)` / `$(LD)` と外部 `strip` / `objcopy` / `ar` 依存が残っていた。

本 Issue では以下を実装・検証し、GNU binutils からの脱却を完了した：
1. `mk/build.mk` の直書き `$(AS)` 全 37 箇所と `$(LD)` 全 13 箇所、`Makefile` の `%.o: %.s`・`STRIP_WITH_DEBUG`、`mk/bootstrap.mk` のステージ `.o` / `strip`、`bootstrap.sh` の `strip_with_debug()` を内蔵 `--as` / `--ld` / `--strip` 既定経路へ統一（`BOOTSTRAP_HOST_TOOLS=1` フォールバックを維持）。
2. 自前 ELF64 `--strip`（[src/backends/common/elf64_strip.scm](../../../../src/backends/common/elf64_strip.scm)）および自前 UNIX `--ar` アーカイバ CLI（[src/backends/common/ar_archive.scm](../../../../src/backends/common/ar_archive.scm)）を Pure Scheme（Self-SAST 0 violations・Wasm 予算除外）で実装。
3. 検証過程で発見した以下 2 件の実バグを根本修正：
   - [src/backends/common/elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm): `proteus_hexp_sec` の分類・GC root・RW セグメント配置および合成境界シンボル `__start_proteus_hexp_sec` / `__stop_proteus_hexp_sec` が未実装だったため、内蔵 `--ld` リンク版 `bin/proteus` で `cng-load-host-export-map!` が `%cng-env-ref` を見つけられず `test_verify_regression` が失敗する不具合を修正。
   - [tests/backend/test_builtin_as.sh](../../../../tests/backend/test_builtin_as.sh): `set -euo pipefail` + `readelf -r | grep -q` による SIGPIPE 誤検知を here-string 比較へ修正。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [src/backends/x86_64/144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)
  - [src/backends/x86_64/144_backend_x86_elf.scm](../../../../src/backends/x86_64/144_backend_x86_elf.scm)
  - [src/backends/common/elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm)
  - [src/backends/common/elf64_strip.scm](../../../../src/backends/common/elf64_strip.scm)
  - [src/backends/common/ar_archive.scm](../../../../src/backends/common/ar_archive.scm)
  - [src/backends/aarch64/154a_aarch64_assembler.scm](../../../../src/backends/aarch64/154a_aarch64_assembler.scm)
  - [src/backends/aarch64/154_backend_aarch64_elf.scm](../../../../src/backends/aarch64/154_backend_aarch64_elf.scm)
  - [src/driver/driver.scm](../../../../src/driver/driver.scm)
  - [src/driver/jit.scm](../../../../src/driver/jit.scm)
  - [Makefile](../../../../Makefile)
  - [mk/build.mk](../../../../mk/build.mk)
  - [mk/bootstrap.mk](../../../../mk/bootstrap.mk)
  - [bootstrap.sh](../../../../bootstrap.sh)
  - [tests/compiler/test_builtin_strip_ar.sh](../../../../tests/compiler/test_builtin_strip_ar.sh)
  - [tests/compiler/test_pure_bootstrap.sh](../../../../tests/compiler/test_pure_bootstrap.sh)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [Makefile](../../../../Makefile)
- [x] [mk/build.mk](../../../../mk/build.mk)
- [x] [mk/bootstrap.mk](../../../../mk/bootstrap.mk)
- [x] [mk/sources.mk](../../../../mk/sources.mk)
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [bootstrap.sh](../../../../bootstrap.sh)
- [x] [src/core/module_header.scm](../../../../src/core/module_header.scm)
- [x] [src/driver/driver.scm](../../../../src/driver/driver.scm)
- [x] [src/driver/entries/compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm)
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm)
- [x] [src/backends/common/elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm)
- [x] [src/backends/common/elf64_strip.scm](../../../../src/backends/common/elf64_strip.scm)（新規）
- [x] [src/backends/common/ar_archive.scm](../../../../src/backends/common/ar_archive.scm)（新規）
- [x] [tests/backend/test_builtin_as.sh](../../../../tests/backend/test_builtin_as.sh)
- [x] [tests/compiler/test_builtin_strip_ar.sh](../../../../tests/compiler/test_builtin_strip_ar.sh)（新規）
- [x] [tests/compiler/test_pure_bootstrap.sh](../../../../tests/compiler/test_pure_bootstrap.sh)

---

## 4. 完了条件 / Success Criteria (DoD)
- [x] `USE_BUILTIN_TOOLS=1`（既定）で `mk/build.mk` / `Makefile` / `mk/bootstrap.mk` が内蔵 `--as` / `--ld` / `--strip` を使用し、`BOOTSTRAP_HOST_TOOLS=1` フォールバックも引き続き動作すること
- [x] `as` / `ld` / `strip` / `objcopy` / `ar` を `PATH` から遮断した状態で `make test_pure_bootstrap` および新規 `test_builtin_strip_ar`（CWE-22/125/190/400 負テスト・`ar rcs` 決定論的再現性含む）が 100% PASS すること
- [x] strip 済みの `bin/proteus-boot`・`bin/proteus`・`bin/proteus-cng`・`bin/proteus-vm` が正常動作し、バイナリサイズ予算および性能回帰閾値（`make test_verify_regression`）を満たすこと
- [x] `make verify_wasm_stubs_parity` が PASS し、`proteus-compiler.wasm`（`< 10 MiB`）および `proteus-codegen-preview.wasm`（`< 7.5 MiB`）のサイズ予算を維持していること
- [x] `./bootstrap.sh`（3 段階 `stage2 == stage3` ビット完全一致）、`bash .githooks/pre-commit`、および `SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）がすべて 100% PASS すること

---

## 5. 検証結果サマリー / Verification Summary
- **`./bootstrap.sh`** (3-stage modular): Stage 0a Self-SAST **0 violation(s)**、Stage 0b/0c PASS、全 14 モジュール + `proteus_kernel_stdlib` + 最終 ELF の `stage2 == stage3` ビット完全一致（`bin/proteus-boot` SHA-256: `806d4da3cf5ea7e4fc4043440f79c812755bbc04cc725112aa261880bac1f507`, `15,281,224 B`）。
- **`make test_pure_bootstrap`**: **19/19 PASS**（`gcc`, `clang`, `as`, `ld`, `objcopy`, `strip`, `ar`, `python`, `python3`, `gosh` 全 10 ツールを exit-99 スタブで遮断した環境で `--target-elf` / `-c` / `--ld` / `--as` / `--ar` / `--strip` / 3 段階純粋ブートストラップ / `make -j4 jit cng vm proteus-cc` 全成功）。
- **`make test_builtin_strip_ar`**: **全 4 グループ PASS**（`--strip-all` 9112 B → 8664 B・`proteus_symtab_sec`/`proteus_globals_sec` 保持・`.symtab` 除去、`--strip-debug` ET_EXEC/ET_REL、5 負テスト、`--ar rcs` 決定論的バイト完全一致・GNU `ar t` 互換・`--ld` 静的リンク exit 42・`--ar x` 一致展開・`rcS`→`rcs`、CWE-22/125/400 拒否）。
- **`make test_builtin_as`**: **6/6 PASS** / **`make test_elf_static_linker`**: **31/31 + E2E PASS** / **`BOOTSTRAP_HOST_TOOLS=1 make -B build/context.o`**: PASS。
- **`bash .githooks/pre-commit`**: PASS（`verify_zero_gauche` / `lint_sexpr` 786 files / `verify_module_headers` / `test_r7rs_traceability` / `verify_wasm_stubs_parity` / `verify_public_claims` / `verify_markdown_links` / `verify_pages_site`）。
- **`SKIP_STATIC_GATES=1 make test_fast`**: PASS（`check_scheme_no_diff`: **0 diff**）。
- **`make test_verify_regression`**: **73/73 PASS**（0 regressions）。
- **備考（既存・スコープ外）**: レガシーモノリシック `build/proteus-fast`（`compiler_entry.scm`）は既存欠落（`src/core/nanopass_meta_extra.scm` 未 include による `proteus_fn_make_fused_attopass_suite` 未定義）により本 Issue 対象外。
