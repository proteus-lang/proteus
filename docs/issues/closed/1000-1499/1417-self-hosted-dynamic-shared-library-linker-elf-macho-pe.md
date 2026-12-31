---
ID: 1417
種別: Feature
優先度: Low
ステータス: Closed
---

# [FEAT/ENH] 自前動的共有ライブラリリンカ（ELF .so / GOT / PLT・Mach-O .dylib・PE .dll）の Scheme 実装による --target=shared / proteus-cc 脱 gcc/cc 化 (ID: 1417)

## 1. 概要 / Summary
従来、Proteus 内蔵リンカ（`link-elf64-relocatable-objects`、`elf64_builder.scm:2998`）は静的 ELF64 実行ファイル（`ET_EXEC`）のみに対応しており、共有ライブラリのリンクは次の 2 経路でホストの `gcc` / `cc` に依存していた。

- **Path A (`proteus --target=shared`)**: [`src/driver/driver.scm`](../../../../src/driver/driver.scm) が C99 ソース・`.h` ヘッダ・Linux `.map` バージョン・スクリプトを出力したうえで、`(%driver-find-host-cc)` 経由で `process-exec` を起動していた。
- **Path B (`proteus-cc -fPIC -shared`)**: [`src/driver/c_driver.scm`](../../../../src/driver/c_driver.scm) の `c-link-objects` は `-shared` 時にホスト `cc -shared` へフォールバックしていた。

本 Issue では **Phase 1（Linux x86-64 ELF64 `ET_DYN` `.so`）・Phase 2（Mach-O 64-bit `.dylib`）・Phase 3（PE32+ `.dll` + `.def` + COFF `.dll.a`）** の自前動的共有ライブラリリンカを純粋 Scheme で実装し、`proteus --target=shared`（Linux x86-64）および `proteus-cc -fPIC -shared` の既定経路を脱 `gcc` / `cc` 化した（`PROTEUS_SHARED_LINKER=host` / `--linker=host` フォールバックを維持）。

---

## 2. トレーサビリティ / Traceability
- 関連ソース・テスト:
  - [src/backends/common/elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm)
  - [src/backends/common/elf64_strip.scm](../../../../src/backends/common/elf64_strip.scm)
  - [src/backends/common/ar_archive.scm](../../../../src/backends/common/ar_archive.scm)
  - [src/backends/common/elf64_shared_linker.scm](../../../../src/backends/common/elf64_shared_linker.scm)
  - [src/backends/common/macho64_dylib_builder.scm](../../../../src/backends/common/macho64_dylib_builder.scm)
  - [src/backends/common/pe64_dll_builder.scm](../../../../src/backends/common/pe64_dll_builder.scm)
  - [src/backends/common/backend_driver.scm](../../../../src/backends/common/backend_driver.scm)
  - [src/backends/common/native_obj_export.scm](../../../../src/backends/common/native_obj_export.scm)
  - [src/backends/common/export_abi.scm](../../../../src/backends/common/export_abi.scm)
  - [src/backends/x86_64/140f_x86_native_ext.scm](../../../../src/backends/x86_64/140f_x86_native_ext.scm)
  - [src/backends/x86_64/144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)
  - [src/driver/driver.scm](../../../../src/driver/driver.scm)
  - [src/driver/c_driver.scm](../../../../src/driver/c_driver.scm)
  - [src/driver/jit.scm](../../../../src/driver/jit.scm)
  - [tests/backend/test_self_hosted_elf_shared_linker.sh](../../../../tests/backend/test_self_hosted_elf_shared_linker.sh)
  - [tests/backend/test_self_hosted_macho_pe_dll.sh](../../../../tests/backend/test_self_hosted_macho_pe_dll.sh)
  - [tests/backend/test_shared_lib_packaging.sh](../../../../tests/backend/test_shared_lib_packaging.sh)
  - [tests/c99/test_c99_fpic_shared.sh](../../../../tests/c99/test_c99_fpic_shared.sh)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 変更ファイル
- [x] [src/backends/common/elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm)（`st_other` 可視性を `sym-vec` index 7 に保持）
- [x] [src/backends/common/backend_driver.scm](../../../../src/backends/common/backend_driver.scm)（`*x86-tls-gd*` 追加）
- [x] [src/backends/x86_64/140f_x86_native_ext.scm](../../../../src/backends/x86_64/140f_x86_native_ext.scm)（オプトイン `R_X86_64_TLSGD` + `__tls_get_addr@PLT` レジスタ/XMM/RFLAGS 退避シーケンス）
- [x] [src/backends/x86_64/144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)（`asm-strip-tlsgd-suffix`、`R_X86_64_TLSGD = 19`、`STT_TLS = 6`）
- [x] [src/driver/driver.scm](../../../../src/driver/driver.scm)（Linux x86-64 `--target=shared` 既定自前化、`PROTEUS_SHARED_LINKER=host|self`、`--build-dylib` / `--build-dll`）
- [x] [src/driver/c_driver.scm](../../../../src/driver/c_driver.scm)（`-ftls-model=global-dynamic`、`--version-script` 検証、`-shared` 自前ディスパッチ、`--whole-archive` 位置保持）
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm)（`--build-dylib` / `--build-dll` バイパス）
- [x] [src/driver/entries/compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm)
- [x] [src/core/module_header.scm](../../../../src/core/module_header.scm)
- [x] [mk/sources.mk](../../../../mk/sources.mk)
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [Makefile](../../../../Makefile)

### 新規ファイル
- [x] [src/backends/common/elf64_shared_linker.scm](../../../../src/backends/common/elf64_shared_linker.scm)（Phase 1: ELF64 `ET_DYN` 共有ライブラリリンカ本体）
- [x] [src/backends/common/macho64_dylib_builder.scm](../../../../src/backends/common/macho64_dylib_builder.scm)（Phase 2: Mach-O 64-bit `.dylib` エミッタ）
- [x] [src/backends/common/pe64_dll_builder.scm](../../../../src/backends/common/pe64_dll_builder.scm)（Phase 3: PE32+ `.dll` / `.def` / COFF `.dll.a` エミッタ）
- [x] [tests/backend/test_self_hosted_elf_shared_linker.sh](../../../../tests/backend/test_self_hosted_elf_shared_linker.sh)
- [x] [tests/backend/test_self_hosted_macho_pe_dll.sh](../../../../tests/backend/test_self_hosted_macho_pe_dll.sh)

---

## 4. セキュリティ脅威モデル・制約 / Security Threat Model & Architectural Constraints
- **Full RELRO + NX + Zero TEXTREL（`DYN-LNK-001`, CWE-119 / CWE-787）**:
  - `.text` / `.rodata` は `PF_R | PF_X` / `PF_R`、`PT_GNU_STACK` は `PF_R | PF_W`（NX）。
  - `PT_GNU_RELRO` が `PT_LOAD[2]`（`.tdata` / `.init_array` / `.fini_array` / `.data.rel.ro` / `.dynamic` / `.got` / `.got.plt`）を専用ページで隔離・保護し、`DT_FLAGS = DF_BIND_NOW`、`DT_FLAGS_1 = DF_1_NOW` を強制。
  - 読み取り専用セクションへの `R_X86_64_PC32`（外部/介在可能）・`R_X86_64_64`・未対応再配置（TEXTREL）を `DYN-LNK-001` で Fail-Closed 拒否。
- **シンボル輸出衛生・バージョン・スクリプト（CWE-200 / CWE-668）**:
  - `parse-elf-version-script`（256 KiB / 4096 パターン上限、コメント未閉・制御文字拒否）で `global:` / `local: *;` を適用し、非公開シンボルを `.dynsym` から除外・ローカル束縛。
- **CLI / `DT_SONAME` / `DT_NEEDED` / パス検証（CWE-20 / CWE-22 / CWE-78）**:
  - `soname`・`DT_NEEDED`・`rpath`・`install_name`・`dll_name`・入出力パスを厳格検証し、シェル非経由の `process-exec` のみ使用。
- **境界検査・リソース上限・Fail-Closed（CWE-125 / CWE-190 / CWE-400 / CWE-755）**:
  - オブジェクト数・セクション数・シンボル数・再配置数・出力サイズ上限、整数オーバーフロー・s32 範囲検査、重複 strong global（`DYN-LNK-004`）、破損 ELF（`C99-LNK-003`）を Fail-Closed 拒否。
- **Self-SAST 0 違反 & Wasm 予算 `+0 B`**:
  - 3 新規モジュールすべて Self-SAST 0 violations、`BACKEND_X86_ELF_PASSES` / `BACKEND_MULTI_TOOLS_PASSES` に隔離配置し Wasm ビルド対象外（`+0 B`）。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] **Phase 1（Linux x86-64 ELF64 `.so`）**:
  - [x] ホスト `gcc` / `cc` / `clang` / `ld` / `ld.bfd` / `ld.lld` / `as` を遮断した環境で `proteus --target=shared` および `proteus-cc -fPIC -shared` が有効な ELF64 `ET_DYN` `.so` を生成
  - [x] `readelf` 検証で `ET_DYN`・4 `PT_LOAD`・`PT_GNU_RELRO`・`PT_GNU_STACK`（`RW`/NX）・`DF_BIND_NOW`・`DF_1_NOW`・ゼロ `TEXTREL`・ゼロ `DF_STATIC_TLS`・`.gnu.hash`+`.hash` を確認
  - [x] `nm -D` 検証でバージョン・スクリプト / `PROTEUS_API` 指定シンボルのみ公開
  - [x] C `dlopen`/`dlsym`・直接リンク・4 スレッド Python `ctypes`・`PROTEUS_SHARED_LINKER=host` フォールバック互換を確認
  - [x] `test_self_hosted_elf_shared_linker`（6/6）・`test_shared_lib_packaging`（6/6）・`test_export_bindings_e2e`（6/6）・`test_c99_fpic_shared`（32/32+9/9）全 PASS
- [x] **Phase 2/3（Mach-O `.dylib` / PE32+ `.dll`）**:
  - [x] `macho64_dylib_builder.scm`（`x86_64`/`arm64`）・`pe64_dll_builder.scm`（`.dll`/`.def`/COFF `.dll.a`）の実装・決定論性・負例検証（`test_self_hosted_macho_pe_dll` 3/3）完了
- [x] **制約・品質ゲート**:
  - [x] Wasm バンドルサイズ影響 `+0 B` ＆ `verify_wasm_stubs_parity` PASS
  - [x] 新規 3 モジュール Self-SAST 0 violations ＆ `lint_sexpr` 789 files PASS
  - [x] `./bootstrap.sh`（3 段階不動点 `stage2 == stage3`）・`bash .githooks/pre-commit`・`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）・`make test_verify_regression`（73/73）全 PASS

---

## 6. 実装中に解決した不具合 / Findings & Fixes
1. **`symbol-map-get` の戻り値仕様**: `elf64_builder.scm` の `symbol-map-get` は `(key . value)` ペアを返すため、`%dyn-map-get` ラッパーを導入し `elf64_shared_linker.scm`（23 箇所）と `macho64_dylib_builder.scm`（1 箇所）へ適用。
2. **`let` 逐次束縛**: `elf64_shared_linker.scm` の 3 箇所（`bucket-sizes`、`got-map`、`rel-dyn-box`）を `let*` に修正。
3. **`elf64-parse-ar-archive` 戻り値構造**: `(vector 'ar-archive path members-vec sym->idx extracted-vec)` 形式に合わせて `%dyn-load-inputs` の `.a` 展開（`--whole-archive` ＆ on-demand）を修正。
4. **`dlopen()` 時の静的 TLS 上限回避**: 既定 `-fPIC`（`R_X86_64_GOTTPOFF`）を維持しつつ、オプトイン `-ftls-model=global-dynamic`（`R_X86_64_TLSGD` + `__tls_get_addr@PLT`）を追加して `proteus --target=shared` の 256 KiB TLS ワークスペースが `DF_STATIC_TLS` なしで `dlopen()` / Python `ctypes` から安全にロード可能にした。
5. **既知の周辺事項（スコープ外）**: `proteus-cc` の `.o` エミッタがグローバル `OBJECT` シンボルに `st_size=0` を出力するため、非 PIC（`-no-pie`）実行ファイルから `R_X86_64_COPY` で共有ライブラリ変数を参照する場合は `-fPIC` が推奨（別 Issue 対象）。

---

## 7. 検証結果 / Verification Results
- **ブートストラップ**: フル 3 段階 `./bootstrap.sh`（Stage 0a Self-SAST 0 violations / Stage 0b Proof Contracts / Stage 0c Self-DAST / `stage2 == stage3`）+ `make -j4 jit cng vm proteus-cc` PASS
  - `bin/proteus-boot`: SHA-256 `4ec1a263d3c75a411c876b37b8ccf81ca22aa2a74e7252aee319b8cecf622b67`（`15,381,632 B`、`sync_public_claims` / `verify_public_claims` PASSED）
- **新規テストスイート**:
  - `make test_self_hosted_elf_shared_linker`: **6/6 PASS**（マスク環境・Full-RELRO/NX/0 TEXTREL/0 DF_STATIC_TLS・`dlopen`/直接リンク/4 スレッド `ctypes`/host パリティ・マルチ TU `-L/-l`/version-script/`--whole-archive`/`LD_PRELOAD`/4 スレッド TLSGD・決定論性・Fail-Closed 負例）
  - `make test_self_hosted_macho_pe_dll`: **3/3 PASS**（Mach-O `x86_64`/`arm64` `.dylib`、PE32+ `.dll`/`.def`/COFF `.dll.a`、決定論性、CWE-20/22/78/125 負例）
- **既存回帰スイート**:
  - `test_shared_lib_packaging`: **6/6 PASS**
  - `test_c99_fpic_shared`: **32/32 unit + 9/9 E2E PASS**
  - `test_c99_tls_pic`: **PASS**（`-O0`/`-O` 4 スレッド pthread 分離・`dlopen`）
  - `test_c99_tls_le`: **15/15 unit + 10/10 E2E PASS**
  - `test_c_lib_ffi_e2e`: **6/6 PASS**（Python ctypes / Go cgo / Rust extern "C" / `build/proteus-modular`）
  - `test_export_bindings_e2e`: **6/6 PASS**（Python 3 / Rust sys+safe / Go cgo / C++20 RAII）
  - `test_export_attestation`: **6/6 PASS**（全 5 ターゲットマニフェスト）
  - `test_elf_static_linker`: **31/31 + E2E PASS**
- **品質ゲート**:
  - Self-SAST（新規 3 モジュール）: **0 violation(s)** each
  - `bash .githooks/pre-commit`: **PASS**（`lint_sexpr` 789 files、`test_lint_dockerfile` 11/11、R7RS Traceability、`verify_module_headers` 17/17、`verify_wasm_stubs_parity`、`verify_public_claims`、`verify_markdown_links` 124 files、`verify_pages_site`、residual check）
  - `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: 0 diff）
  - `make test_verify_regression`: **73/73 PASS**
