---
ID: 1275
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] Backend Phase B3: AArch64 バックエンドの `L_asm_aarch64` 構造化・欠落 C99 命令補完 ＆ Peephole 導入 (ID: 1275)

## 1. 概要 / Summary
2,209 行のモノリスだった [150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm) を、拡張済み `L_asm_aarch64` IR を通す 5 ファイル構造化パイプライン（[150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm) → [153_backend_aarch64_peephole.scm](../../../../src/backends/aarch64/153_backend_aarch64_peephole.scm) → [150b_aarch64_emit.scm](../../../../src/backends/aarch64/150b_aarch64_emit.scm) + [150c_aarch64_runtime_stubs.scm](../../../../src/backends/aarch64/150c_aarch64_runtime_stubs.scm) + スリムオーケストレータ [150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm)）へ分割し、`phase-b3 (#1275)` 欠落命令 12 種・C99 メタ句・PC 相対 `.rodata` `switch` ジャンプテーブル・Peephole 規則・[154a_aarch64_assembler.scm](../../../../src/backends/aarch64/154a_aarch64_assembler.scm) / [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm) 同期を完了した。

### 主な達成内容と実装時の重要発見・修正
1. **LIR オペコード網羅率 `96/117` → `108/117`（deferred 9）**: `%not`, `%push`, `%pop`, `%bitcast-f64-to-i64`, `%bitcast-i64-to-f64`, `%c-atomic-{load,store,xchg,cmpxchg,fetch-op}`, `%c-alloca`（`x29` FP フレーム＋`adds`/`b.cc`/`brk #0` 保護）, `%inline-asm`（CWE-94/116 `arm-security-error` Fail-Closed）を全実装し、[verify_backend_opcode_conformance.py](../../../../scripts/verify_backend_opcode_conformance.py) から 12 件を全削除して Portable C と同等のパリティを達成。
2. **29-bit djb2 シンボルハッシュ衝突解消**: ネイティブ自己コンパイル時に `backend_multi_tools` シンボルテーブル内で `'x1` vs `'vs`（`1501163010`）と `'d0` vs `'br`（`1500993794`）の衝突を検出・解消（`L_asm_aarch64` で `br` → `br-reg`、`vs` → `cc-vs`＋`%arm-cc->str` 出力変換）。再ビルド後に衝突 **0 件** を確認。
3. **`L_asm_aarch64` 終端名衝突解消**: `str`（ARM64 ストア命令 vs string 終端）を `txt` へ変更し、`integer` 終端から未使用 `bytes` を除去（`L_asm_x86` は無改変）。
4. **`154a_aarch64_assembler.scm` / `elf64_builder.scm` 同期と不具合修正**: `mvn`/`ldar{,h}`/`stlr{,h,b}`/`ldaxr{,h,b}`/`stlxr{,h,b}`/`clrex`/`brk #imm16`/`movz`/`movn`/`movk` 追加、`add`/`adds`/`sub`/`subs` の `sp` 拡張レジスタ形式修正、`.set`/`.equiv` 循環検出（CWE-835）、`.word symA - symB` / `R_AARCH64_PREL32`（`261`, CWE-190/125）、`pass1` 終端閉じ括弧の是正。
5. **Scheme `*strings*` ドットペア対応**: `select-instructions-aarch64` の `norm-strings` で `(label . str)` と `(label (bytes ...))` の双方を受理するよう修正。

---

## 2. トレーサビリティ / Traceability
- 設計仕様書:
  - [DSN-33-13 型付き機械語 LIR・2層 Dialect 分離・ゼロコスト ABI ＆ 多重ターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.5, §7）
  - [DSN-33-31 Zero-libc / Freestanding Pure Scheme ベアメタルランタイム包括設計書](../../../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [DSN-33-50 C99 ↔ Scheme シームレス双方向連携アーキテクチャ設計書](../../../designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md)
- 前提完了 Issue:
  - [Issue #1268](1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md)（F0-a）
  - [Issue #1269](1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md)（F0-b）
  - [Issue #1272](1272-backend-b0-fix-test-c-remainder-and-add-lir-opcode-conformance-gate.md)（B0）
  - [Issue #1273](1273-backend-b1-extract-shared-common-driver-parallel-copy-and-data-stubs.md)（B1）
  - [Issue #1274](1274-backend-b2-modularize-portable-c-backend-meta-clauses-and-ubsan-diff.md)（B2）
- 後続連携 Issue:
  - [Issue #1276](../../1276-backend-b4-cross-backend-4way-differential-oracle-and-ci-gate.md)（Backend Phase B4）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [backend_lang.scm](../../../../src/backends/common/backend_lang.scm)
- [x] [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm)
- [x] [150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm)（新設）
- [x] [150b_aarch64_emit.scm](../../../../src/backends/aarch64/150b_aarch64_emit.scm)（新設）
- [x] [150c_aarch64_runtime_stubs.scm](../../../../src/backends/aarch64/150c_aarch64_runtime_stubs.scm)（新設）
- [x] [153_backend_aarch64_peephole.scm](../../../../src/backends/aarch64/153_backend_aarch64_peephole.scm)（新設）
- [x] [150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm)（スリム化）
- [x] [154a_aarch64_assembler.scm](../../../../src/backends/aarch64/154a_aarch64_assembler.scm)
- [x] [verify_backend_opcode_conformance.py](../../../../scripts/verify_backend_opcode_conformance.py)
- [x] [sources.mk](../../../../mk/sources.mk)（`BACKEND_AARCH64_PASSES`；`WASM_COMPILER_SRCS` / `WASM_CC_SRCS` 無改変）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk), [test_c99.mk](../../../../mk/test_c99.mk), [Makefile](../../../../Makefile)
- [x] [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm), [module_header.scm](../../../../src/core/module_header.scm), [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
- [x] [test_aarch64_b3_ir_c99_peephole.scm](../../../../tests/backend/test_aarch64_b3_ir_c99_peephole.scm)（新設）
- [x] [test_backend_aarch64.scm](../../../../tests/backend/test_backend_aarch64.scm), [test_aarch64_elf_e2e.sh](../../../../tests/backend/test_aarch64_elf_e2e.sh)
- [x] [README.md](../../../../README.md), [SECURITY.md](../../../../SECURITY.md), [index.html](../../../../site/index.html), [VERIFIED_MANIFEST.md](../../../../benchmarks/VERIFIED_MANIFEST.md), `bin/proteus-boot`（`verify_public_claims.py --sync` 同期）

---

## 4. 検証結果 / Verification Results
Target Branch: `feat/1275-backend-b3-aarch64-l-asm-and-c99-parity`

| 検証ゲート | 結果 | 詳細 |
| :--- | :---: | :--- |
| `make test_aarch64_b3` | **PASS** | **38/38**（`L_asm_aarch64?` 4/4、12 命令、メタ句、密 `switch` JT、Peephole 正負例 14/14、CWE-94/116 Fail-Closed 4/4） |
| `make test_aarch64` | **PASS** | **80/80**（新規 ARMv8.1-A エンコード、`add`/`sub sp`、`.set` 循環 CWE-835、`PREL32` 負例含む） |
| `make test_backend_opcode_conformance` | **PASS** | **8/8** + **4/4**（`x86_64 112/117`, `c 108/117`, `wasm 100/117`, **`aarch64 108/117 (deferred 9)`**）+ 負例 `--self-test 3/3` |
| `make test_aarch64_elf_e2e` | **PASS** | Part A **93/93** GNU `as` ビット完全一致、Part B **9/9** Direct ELF64 QEMU、Part C ET_REL+`--ld` exit `55` & 混在アーキ拒否、Part D switch JT/atomics/bitcast/alloca/`.weak`/`.set` QEMU exit **`42`**（Direct ELF64・ET_REL/`--ld`・GNU `as`/`ld` 全一致） |
| `make test_aarch64_qemu` | **PASS** | **206/206**（Smoke 9/9, Synapse Concurrency 71/71, R7RS Values 17 + Char 109） |
| `./bootstrap.sh` | **PASS** | `stage2-modular == stage3-modular`（14 モジュール + stdlib ビット完全一致）、Stage 0c **49/49**、`bin/proteus-boot` SHA-256 `afc4112d8a5fb971ff8f3086d319dca749a9d16a924e15bf14ae7c0927fc8da3`（`11,285,832 B`） |
| `verify_public_claims.py --sync` / `--check` | **PASS** | 公開ハッシュ・マニフェスト同期済み |
| `make -j4 jit cng vm proteus-cc` | **PASS** | 全 4 ネイティブバイナリ再ビルド完了 |
| `make test_proteus_codegen_preview_wasm_e2e` | **PASS** | **5/5**（`proteus-codegen-preview.wasm` **`7,326,237 B`** / **`6.99 MiB < 7.5 MiB`**, `imports=4`、3 ターゲット決定論性） |
| `make test_wasm_pipeline_parity_e2e` | **PASS** | **4/4**（`hof 640.25 ms < 750 ms`） |
| `make test_backend_common_shared` / `test_polyglot_dispatch` / `test_nanopass` / `check_scheme_no_diff` | **PASS** | **51/51** / **35/35** / Phase 4 **48/48** / **0 diff** |
| `verify_zero_gauche` / `lint_sexpr` / `test_lint_sexpr` / `test_r7rs_traceability` / `verify_wasm_stubs_parity` / `verify_pages_site.py` | **PASS** | `681` ファイル, `27` テスト, `196 .sld`, `86 .scm`, `17/23/3` + 11 passes |
| `gc_backend_multi_tools.s` djb2 symtab 監査 | **PASS** | シンボルハッシュ衝突 **0 件** |
