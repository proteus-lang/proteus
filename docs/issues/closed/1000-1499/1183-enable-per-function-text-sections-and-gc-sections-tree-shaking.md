---
ID: 1183
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-20
---

# [FEAT/ENH] 内蔵アセンブラ／ELF64 出力の関数単位セクション保持（`-ffunction-sections` 実効化）＆ `SHF_GNU_RETAIN`・初期化監査による `--gc-sections` Tree-Shaking 完全有効化 (ID: 1183)

## 1. 概要 / Summary

実測調査の結果、当初想定と異なり **x86-64 アセンブリ出力自体はすでに関数単位・クロージャ単位のサブセクションを出力しており、内蔵リンカ `--ld` もセクション単位 GC を実装済み** であることが判明した。一方で、内蔵アセンブラ／ELF64 リロケータブル出力がそれらを固定 7 セクションへ潰しているため、`--gc-sections` が実質無効化されていた。

### 事前調査で判明した実測事実と真因（3 件）

1. **既存機能の実態（すでに実装済み）**:
   - [`src/backends/x86_64/140c_x86_layout.scm`](../../../../src/backends/x86_64/140c_x86_layout.scm)（L1070, L1075）は `.section .text.<label>,"ax",@progbits` を、[`src/backends/x86_64/140e_x86_runtime_stubs.scm`](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)（L930）は `.section .data..L_static_closure_<sym>,"aw",@progbits` をすでに出力している（`build/proteus_kernel_stdlib.s` で `.section .text.*` が **961 件**、GNU `as --64` 出力では **3,550 セクション**）。
   - [`src/backends/common/elf64_builder.scm`](../../../../src/backends/common/elf64_builder.scm)（L1624 `elf64-gc-parsed-objects!`）の内蔵 `--ld` はすでに到達可能性 GC を備え、最小プログラム `(display "hi")` + `proteus_kernel_stdlib`（多セクション `.o`）を **`1,242,784 B → 170,992 B`（-86.2%）** へ縮小できる。GNU `ld --gc-sections` でも **`257,792 B`（-79.3%、`.text` `913,895 → 105,792 B` [-88.4%]）** に縮小でき、いずれも実行結果 `"hi"` が一致する。
2. **主真因（Primary）: 内蔵アセンブラ／`build-elf64-relocatable` による固定 18 セクション潰し込み**:
   - [`src/backends/x86_64/144a_x86_assembler.scm`](../../../../src/backends/x86_64/144a_x86_assembler.scm)（`%assemble-x86-relocatable-impl` / `asm-sec->shndx`）および [`src/backends/common/elf64_builder.scm`](../../../../src/backends/common/elf64_builder.scm)（`build-elf64-relocatable` L787）が、全 `.section .text.*` / `.data.*` / `.rodata.*` / `.bss.*` を 7 個の固定基底セクション（`1..7`、計 18 セクションヘッダ）へ合流させている。
   - その結果、`--emit-obj` / `--as` 経由の `build/proteus_kernel_stdlib_gc.o`・`build/proteus_stdlib_gc.o`・`build/lint_sexpr`・`build/verify_r7rs_traceability` 等の `.o` が単一 `.text` になり、GNU `ld --gc-sections` でも内蔵 `--ld` でも未使用関数を除去できていない。
3. **副真因（Secondary）: `SHF_GNU_RETAIN`（`#x200000`）欠落**:
   - [`src/backends/common/elf64_builder.scm`](../../../../src/backends/common/elf64_builder.scm)（L879–L882）が `proteus_globals_sec` と `proteus_symtab_sec` に `SHF_GNU_RETAIN`（`#x200000`）を付与していない（GNU `as` は `"aR"` を付与）。外部リンカ（GNU `ld --gc-sections` / `lld`）での安全保持を保証するため明示付与が必要。
4. **三次真因（Tertiary）: `proteus_stdlib_init` の残留強参照**:
   - `build/proteus_kernel_stdlib.s` 内の `proteus_stdlib_init` には `proteus_fn_*` への直接参照が **19 件**（`lib/core/bitwise.scm` のランタイム別名初期化 `bitwise-if`, `bit-field` 等やスローパス呼び出し）残存しており、フル `proteus_stdlib` 側にも同様の初期化強参照（99 件）が存在する。`check_scheme_no_diff` `0 diff` を維持するため `.s` 生成は不変とした。

---

## 2. トレーサビリティ ＆ セキュリティ評価 / Traceability & Security

- 関連資料:
  - [DSN-33-12: 階層型パス ＆ 分割コンパイル基盤](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-31: Zero-libc Pure Scheme Bare-Metal Runtime](../../../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [Issue #1150: 段階 3 ライブラリ単位 `.ubc`/`.ucng` キャッシュ ＆ AOT 分割 `.o` リンク (Closed)](1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)
  - [Issue #1151: 段階 4 カーネル ABI バージョニング・宣言的 JIT 契約・Workbench 分離 (Closed)](1151-add-kernel-abi-versioning-declarative-jit-intrinsics-and-full-library-decoupling.md)
  - [Issue #1182: `PROTEUS_STD_LIBS` 最小カーネル層 2 層分割 (Closed)](1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)
  - [Issue #1184: `bin/proteus` モジュラー分割ビルド化 ＆ プロファイル導入 (関連)](../../1184-modularize-proteus-interpreter-build-and-add-lib-profiles.md)
  - [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md)

### 脅威分析・セキュリティ・正当性要件

- **16-bit `e_shnum` / `st_shndx` オーバーフロー（CWE-190 / CWE-787）**: ELF64 の `e_shnum` と `Elf64_Sym.st_shndx` は `SHN_LORESERVE = 65280` 未満の 16-bit 値である。動的サブセクション数に安全上限（`28000` セクション、`e_shnum <= 56018`）を設け、上限超過時は基底セクション（`.text` / `.data` / `.rodata` / `.bss`）へ安全にフォールバックし、破損 ELF 生成を防止する。
- **GC ルート・シンボル表の誤除去**: `proteus_globals_sec`（Exact GC グローバルルート表）と `proteus_symtab_sec`（シンボル名表）に `SHF_GNU_RETAIN`（`#x200000`）を付与し、`ET_REL` に `EI_OSABI=3`（`ELFOSABI_GNU`）を設定して GNU `ld --gc-sections` および内蔵 `--ld` の双方で `__start_*` / `__stop_*` 境界と全内容を確実に生存させる。
- **`O(sections × relocs)` DoS / ビルド遅延（CWE-400）**: `elf64-build-rela-section` をセクション毎に全件走査せず、`reloc-records` を 1 パス `O(relocs)` でセクション別バケットへ分類し、空でない `.rela.<extra>` のみ出力する。
- **セクション内 vs セクション間リロケーション誤解決**: `rel32` / `sym_diff32` の直接解決は「同一の正確なセクション ID（`(eqv? sec target-sec)`）」の場合のみ許可する。異なる `.text.<fn>` 間の分岐・呼出は必ず `R_X86_64_PLT32` / `R_X86_64_PC32` リロケーションとして出力し、リンカのセクション再配置・削除後も正確なオフセットを保つ。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [`src/backends/x86_64/144a_x86_assembler.scm`](../../../../src/backends/x86_64/144a_x86_assembler.scm)（`%assemble-x86-relocatable-impl` の動的サブセクション `.text.*` / `.data.*` / `.rodata.*` / `.bss.*` 追跡、`28000` 上限ガード、セクション ID 厳密比較による `rel32` / `sym_diff32` 解決、`assembled` 第 13 要素 `extra-sections` 追加）
- [x] [`src/backends/common/elf64_builder.scm`](../../../../src/backends/common/elf64_builder.scm)（`elf64-build-rel-symtab-with-sections` / `build-elf64-relocatable` の動的セクションヘッダ・`.shstrtab`・`STT_SECTION` `1..N` 出力、`SHF_GNU_RETAIN`（`#x200000`）付与、`ET_REL` `ELFOSABI_GNU`、`O(relocs)` `.rela.*` バケット化）
- [x] [`src/backends/x86_64/140e_x86_runtime_stubs.scm`](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm), [`src/core/c_driver_module_header.scm`](../../../../src/core/c_driver_module_header.scm)（`proteus_stdlib_init` 強参照監査、新設ヘルパーのエクスポート追加）
- [x] [`tests/backend/test_elf_sections_and_reloc.scm`](../../../../tests/backend/test_elf_sections_and_reloc.scm), [`tests/backend/test_gc_sections_tree_shaking.sh`](../../../../tests/backend/test_gc_sections_tree_shaking.sh)（新規）, [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk), [`Makefile`](../../../../Makefile)（動的セクション・`SHF_GNU_RETAIN`・リロケーション単体テストおよび Tree-Shaking E2E 検証ターゲット追加）
- [x] [`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md)（`hi.scm`・`build/lint_sexpr`・`build/verify_r7rs_traceability`・`test_split_link` の Before/After バイナリサイズ記録）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1183-enable-per-function-text-sections-and-gc-sections-tree-shaking`

1. **Step 1: 内蔵アセンブラ動的サブセクション対応（`src/backends/x86_64/144a_x86_assembler.scm`）**:
   - `%assemble-x86-relocatable-impl` を拡張し、基底 7 セクション（`1..7`: `.text`, `.rodata`, `.data`, `.bss`, `.init_array`, `proteus_globals_sec`, `proteus_symtab_sec`）に加えて、名前付きサブセクション（`.text.<name>`, `.data.<name>`, `.rodata.<name>`, `.bss.<name>`）を個別の動的セクション ID として記録する。
   - 動的サブセクション数が `28000` に達した場合は基底セクションへ安全にフォールバックする（`SHN_LORESERVE = 65280` 対策）。
   - `rel32` / `sym_diff32` の直接インプレース解決条件を「`(eqv? sec target-sec)`（正確な同一セクション ID）」へ厳格化し、別 `.text.<fn>` 間は必ず `R_X86_64_PLT32` / `R_X86_64_PC32` を出力する。
   - 戻り値 `assembled` に任意の第 13 要素 `extra-sections`（空リスト時は既存 12 要素と完全互換）を追加する。
2. **Step 2: ELF64 リロケータブル出力・`SHF_GNU_RETAIN`・`O(relocs)` `.rela.*`（`src/backends/common/elf64_builder.scm`）**:
   - `elf64-build-rel-symtab-with-sections` と `build-elf64-relocatable` を拡張し、動的セクションヘッダ、動的 `.shstrtab`、全セクション `1..N` 分の `STT_SECTION` シンボルを出力する。
   - `proteus_globals_sec` および `proteus_symtab_sec` のセクションフラグに `SHF_GNU_RETAIN`（`#x200000`）を追加し、`ET_REL` ヘッダに `ELFOSABI_GNU`（`3`）を設定する。
   - `reloc-records` を 1 パス `O(relocs)` でセクション別バケットへ分類し、空でない `.rela.<extra>` のみを出力する。
3. **Step 3: 多セクション `.o` に対する内蔵 `--ld` / GNU `ld --gc-sections` 整合検証**:
   - `--emit-obj` / `--as` が生成する `build/proteus_kernel_stdlib_gc.o`・`build/proteus_stdlib_gc.o`・`build/lint_sexpr`・`build/verify_r7rs_traceability`・`test_split_link` に対し、GNU `ld --gc-sections` と内蔵 `--ld` 双方で大幅なサイズ縮小と実行結果一致を確認する。
4. **Step 4: `proteus_stdlib_init` 残留強参照の監査・整理**:
   - `proteus_kernel_stdlib` 内の `proteus_fn_*` 強参照 19 件（`bitwise.scm` 等）およびフル `proteus_stdlib` の初期化強参照 99 件を精査し、`check_scheme_no_diff` `0 diff` 維持のため `.s` 生成は不変とした。
5. **Step 5: 単体・E2E Tree-Shaking テスト追加**:
   - [`tests/backend/test_elf_sections_and_reloc.scm`](../../../../tests/backend/test_elf_sections_and_reloc.scm) に動的 `.text.<fn>` / `.data.<sym>` セクション、セクション間リロケーション、`SHF_GNU_RETAIN` フラグ、`ELFOSABI_GNU` の単体テストを追加する。
   - [`tests/backend/test_gc_sections_tree_shaking.sh`](../../../../tests/backend/test_gc_sections_tree_shaking.sh)（＋`mk/test_compiler.mk` の `test_gc_sections_tree_shaking` ターゲット）を新設し、最小プログラムで未使用 stdlib 関数が `nm` から消去されること、GNU `ld --gc-sections` と内蔵 `--ld` 双方でサイズ削減されること、GC・例外・継続・シンボル表が正常動作することを自動検証する。
6. **Step 6: ベンチマーク記録 ＆ 全品質ゲート検証**:
   - `hi.scm`・`build/lint_sexpr`・`build/verify_r7rs_traceability`・`test_split_link` の Before/After バイナリサイズと `.text` サイズを [`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md) へ記録し、`./bootstrap.sh`（`stage2 == stage3`）を含む全品質ゲートを通過させて完了とする。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `--emit-obj` / `--as` が関数・クロージャ単位の `.text.<sym>` / `.data.<sym>` サブセクションを保持した ELF64 `.o` を生成し、`proteus_globals_sec`・`proteus_symtab_sec` に `SHF_GNU_RETAIN`（`#x200000`）が付与されること。
- [x] `test_gc_sections_tree_shaking` にて、最小プログラム `(display "hi")` + `proteus_kernel_stdlib_gc.o` から未参照ライブラリ関数が `nm` 上で除去され、GNU `ld --gc-sections` および内蔵 `--ld` の双方で従来（`~1.24 MB`）比 **70% 以上** のサイズ縮小が達成されること。
- [x] `proteus_globals_sec` / `proteus_symtab_sec` / DWARF / Exact GC ルート走査・例外・継続に退行がないこと。
- [x] Before/After バイナリサイズ（`hi.scm`・`build/lint_sexpr`・`build/verify_r7rs_traceability`・`test_split_link`）が [`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md) へ記録されていること。
- [x] `make test_elf_sections_and_reloc`, `make test_builtin_ld`, `make test_differential_elf`, `make test_gc_sections_tree_shaking`, `make test_split_link`, `make test_in_memory_pipeline`, `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）, `make test_fast`, `make test_verify_regression`, `make test_r7rs_aot`（`923/923`）, `make test_r7rs_jit_cng`（`923/923×4`）, `bash .githooks/pre-commit` がすべて PASS すること。

---

## 6. 検証結果 / Verification Results

- **完了日**: `2026-12-20`
- **ブランチ**: `feat/1183-enable-per-function-text-sections-and-gc-sections-tree-shaking`
- **主な実測結果**（詳細: [`benchmarks/BASELINE.md`](../../../../benchmarks/BASELINE.md)）:
  - `hi.scm` + `build/proteus_kernel_stdlib_gc.o` (GNU `ld --gc-sections`): `1,242,784 B → 240,864 B`（**-80.6%**、`proteus_fn_` `812 → 76`［**736 個除去**］）。
  - `hi.scm` + `build/proteus_kernel_stdlib_gc.o` (built-in `--ld`): `1,126,656 B → 216,040 B`（**-80.8%**）。
  - `build/lint_sexpr`: `1,400,712 B → 501,512 B`（**-64.2%**、`size` text `1,240,247 → 440,775 B`［**-64.5%**］）。
  - `build/verify_r7rs_traceability`: `2,390,936 B → 703,304 B`（**-70.6%**）。
  - `build/test_split_lib_app`: `1,243,424 B → 311,928 B`（**-74.9%**）/ `build/test_split_mono_app`: `2,388,568 B → 446,216 B`（**-81.3%**）。
  - 中間 `.o` セクション数: `build/proteus_kernel_stdlib_gc.o` `18 → 3,562`（`SHF_GNU_RETAIN` `WAR`/`AR`, `ELFOSABI_GNU`）、`build/proteus_stdlib_gc.o` `18 → 6,864`。
- **品質ゲート**:
  - `make test_elf_sections_and_reloc`: **80/80 PASS** / `make test_gc_sections_tree_shaking`: **PASS**（4/4）/ `make test_builtin_ld`: **9/9 PASS** / `make test_differential_elf`: **13/13 PASS** / `make test_split_link`: **PASS** / `make test_in_memory_pipeline`: **6/6 + CLI/セキュリティ PASS**。
  - `./bootstrap.sh`: **PASS**（`stage2-modular == stage3-modular`, SHA-256 `5a148b3e65380fd4a37310b93509cdfbd9d40f14c8bd0d26bdfbb8bc2d325dd6`, 全 14 モジュール＋`proteus_kernel_stdlib` 完全一致、`bin/proteus-boot` 更新済み）。
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_compiler_kernel_boundary verify_kernel_boundary check_scheme_no_diff`: 全 **PASS**（517 ファイル, 27 テスト, 168 `.sld` + 67 `.scm`, `nm` Net+Workbench `0`, `0 diff` baseline=`aadfd13`）。
  - `make test_fast`: **PASS** / `make test_verify_regression`: **73/73 PASS** / `make test_r7rs_aot`: **923/923 PASS**（15.62s）+ `#1064` PASS / `make test_r7rs_jit_cng`: **923/923 × 4**（`bin/proteus` 6.04s, `bin/proteus-cng` 16.25s, `--no-jit` 7.14s, `bin/proteus-vm` 6.30s）+ `#1063` 4/4 **PASS**。
