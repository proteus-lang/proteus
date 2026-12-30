---
ID: 1325
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] C ホスト主導（Mode 2）共有ランタイム API（`proteus_rt_init` / `proteus_handle_t` / `exit-frame`）＆ ネイティブ `--target=obj` 直接 `(define-export ...)` 輸出 (ID: 1325)

## 1. 概要 / Summary

現行の共有ライブラリ輸出（[Issue #1138](./1138-implement-c-abi-shared-library-export-and-ffi-templates.md)）および Phase F3 双方向コールバック基盤（[Issue #1306](./1306-polyglot-driver-unification-wasm32-dual-mode-and-f3-callbacks.md)）で未完となっていた以下 2 点を実装した。

1. **C ホスト `main()` 主導（Mode 2）共有ランタイム C API**: [DSN-33-14](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md) 準拠の `proteus_rt_init()` / `proteus_rt_shutdown()` / `proteus_rt_config_t` / 64-bit 世代カウンタ付き `proteus_handle_t` (`[gen:32 | idx:32]`) / `proteus_handle_release()` / `proteus_handle_is_valid()` / `proteus_last_error_message()` / `proteus_last_error_code()` / `proteus_exit_frame_t` / `proteus_exit_frame_current()` を公開 C99 ヘッダ＆ネイティブランタイムとして実装した。
2. **ネイティブ `--target=obj` / `--target=aarch64-obj` 直接 `(define-export ...)` 出力**: 外部 C コンパイラ非依存（`PROTEUS_CC_HOST=/nonexistent/proteus-no-cc`）で x86-64 / AArch64 ELF64 `ET_REL` `.o` と Mode 2 `<stem>.h` を直接生成し、公開シンボルのみ `STB_GLOBAL` / `STV_DEFAULT` とする厳格なシンボル可視性フィルタを接続した。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1138 (C ABI 共有ライブラリ輸出 ＆ FFI テンプレート)](./1138-implement-c-abi-shared-library-export-and-ffi-templates.md)
  - [Issue #1306 (Polyglot ドライバ統合 ＆ Phase F3 双方向コールバック)](./1306-polyglot-driver-unification-wasm32-dual-mode-and-f3-callbacks.md)
- 関連・後続 Issue:
  - [Issue #1326 (クロス OS 共有ライブラリ実運用化 ＆ CMake/pkg-config 自動出力)](../../1326-cross-os-shared-library-dylib-dll-and-cmake-pkgconfig-export.md)
  - [Issue #1328 (Proof-Carrying ABI マニフェスト輸出)](../../1328-proof-carrying-abi-attestation-manifest-export.md)
  - [Issue #1329 (Phase F4: 言語境界越え LIR 最適化 ＆ Shadow Memory 保護)](../../1329-polyglot-phase-f4-cross-language-lir-opt-and-shadow-memory.md)

---

## 3. セキュリティ・境界・不変条件 / Security & Invariants

1. **CWE-416（Use-After-Free / 世代ハンドル検証）**: `proteus_handle_t` は 64-bit `[gen:32 | idx:32]` 構造とし、別途 `proteus_rt_handle_used[4096]` 配列を持つことで fixnum `0` 値も安全に格納する。解放済み・世代不一致・範囲外スロット・`0` ハンドルの参照および二重解放を **`FFI-HANDLE-002`** (`PROTEUS_ERR_INVALID_HANDLE = -7`) として Fail-Closed 拒否する。
2. **CWE-755（例外境界越え破壊）**: 全 Mode 2 トランポリンおよび `proteus_rt_init` に例外ハンドラフレーム（x86-64: 40 B, AArch64: 48 B `[+40]=x30`）を張り、Scheme 例外を **`FFI-EXN-BARRIER-001`** (`PROTEUS_ERR_EXCEPTION = -6`) として固定長 256 B NUL 終端バッファに記録・返却し、C ホストプロセスの異常終了を防止する。
3. **CWE-400（リソース枯渇）**: ハンドルテーブル上限 `4,096` スロット（満杯時 `-8`）、固定長 256 B エラーバッファ、`bytes-slice` / `bytes-out` 上限 `16 MiB`、`heap_bytes` 上限 `16 GiB` を強制する。
4. **CWE-22（パストラバーサル）**: `.o` および自動生成 `<stem>.h` の出力パスをすべて `diagnostic-safe-output-path?` で検証する。
5. **シンボル可視性・TLS 非破壊・Wasm 予算**:
   - ELF64 `ET_REL` `.o` では 7 個の Mode 2 API と `<mod>_<fn>` エクスポート（および未定義外部シンボル）のみ `STB_GLOBAL` / `STV_DEFAULT` とし、内部 `proteus_fn_*` / `proteus_gvar_*` / `scheme_entry` / `_start` / `proteus_gc_*` は `STB_LOCAL` に降格する。
   - x86-64 Mode 2 生成コードは `%fs` を一切使用せず（glibc TLS 非破壊）、AArch64 Mode 2 生成コードは `tpidr_el0` を一切上書き・逆参照しない。
   - [native_obj_export.scm](../../../../src/backends/common/native_obj_export.scm) は `WASM_CODEGEN_PREVIEW_SRCS` / `WASM_COMPILER_SRCS` から除外し、`proteus-codegen-preview.wasm = 7,469,464 B (7.12 MiB < 7.50 MiB)` を維持した。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [export_abi.scm](../../../../src/backends/common/export_abi.scm)（`*native-export-mode*` / フック / `*mode2-api-symbols*` / `export-abi-mode2-c-fn-name`）
- [x] [native_obj_export.scm](../../../../src/backends/common/native_obj_export.scm)（新規：Mode 2 C99 ヘッダ出力・ELF 可視性フィルタ・x86-64 / AArch64 共有ランタイム＆トランポリン生成・`native-obj-export-register-hooks!`）
- [x] [module_header.scm](../../../../src/core/module_header.scm)（公開シンボル 13 個エクスポート）
- [x] [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) / [140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm) / [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) / [141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm) / [142_backend_x86_freestanding.scm](../../../../src/backends/x86_64/142_backend_x86_freestanding.scm) / [144_backend_x86_elf.scm](../../../../src/backends/x86_64/144_backend_x86_elf.scm)
- [x] [143d_x86_cfg_liveness.scm](../../../../src/backends/x86_64/143d_x86_cfg_liveness.scm) / [143e_x86_sched.scm](../../../../src/backends/x86_64/143e_x86_sched.scm)（副次修正：非 `c-tu` の `mov rax, [rax - 1/+7]` ペアチェック展開が暗黙に `rcx` + `RFLAGS` を上書きしトラップし得る点をモデル化＆スケジューラバリア化）
- [x] [150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm) / [150b_aarch64_emit.scm](../../../../src/backends/aarch64/150b_aarch64_emit.scm) / [150c_aarch64_runtime_stubs.scm](../../../../src/backends/aarch64/150c_aarch64_runtime_stubs.scm) / [154_backend_aarch64_elf.scm](../../../../src/backends/aarch64/154_backend_aarch64_elf.scm)
- [x] [driver.scm](../../../../src/driver/driver.scm) / [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm) / [sources.mk](../../../../mk/sources.mk) / [test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile)
- [x] [test_native_obj_export_mode2.sh](../../../../tests/backend/test_native_obj_export_mode2.sh)（新規）

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] 外部 C ホストが `proteus_rt_init()` 〜 `proteus_rt_shutdown()` および `[gen:32 | idx:32]` の `proteus_handle_t` で `.o` の Scheme エクスポート関数・双方向コールバックを安全に呼び出せること
- [x] `proteus export --target=obj`（および `--target=aarch64-obj`）が外部 C コンパイラ非依存でリンク可能な ELF64 `.o` と `<stem>.h` を生成し、公開シンボルのみ `STB_GLOBAL`/`STV_DEFAULT` であること
- [x] `tests/backend/test_native_obj_export_mode2.sh`（x86-64 PIE、12,000 回 Moving GC ストレス、fixnum `0` ハンドル、双方向 C↔Scheme 再入＆`proteus_exit_frame_t` magic 検証、CWE-416/755/22 負例、フリースタンディング AArch64 `qemu-aarch64` 実行）が 100% PASS すること
- [x] `./bootstrap.sh`（`stage2 == stage3`）、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff` 0 diff）、`make test_polyglot_f1_f2`（10/10）、`make test_polyglot_f3_callbacks`（9/9）、`make test_c_lib_ffi_e2e`（6/6）、`make test_proteus_codegen_preview_wasm_e2e`（7/7, `7.12 MiB < 7.50 MiB`）、`make test_verify_regression`（73/73）、`make test_binary_code_size_compression`（21/21）がすべて PASS すること

---

## 6. 検証結果サマリー / Verification Summary

- `bin/proteus-boot`: `14,462,288 B`, SHA-256 `6c61b430438c9bbeb7a930a52aeb6a0d89ee7a46acbebc03a9b1837e6b505a31` (`stage2 == stage3` ビット完全一致)
- `build/proteus-codegen-preview.wasm`: `7,469,464 B` (`7.12 MiB < 7.50 MiB`, `imports=4`)
- `tests/backend/test_native_obj_export_mode2.sh`: Group 1–4 全 PASS（x86-64 公開シンボル 20 個のみ / AArch64 `qemu-aarch64` フリースタンディング全チェック PASS）
- `tests/backend/test_polyglot_f3_callbacks.sh`: `PASS=9 FAIL=0`（副次修正：`143d_x86_cfg_liveness.scm` / `143e_x86_sched.scm` のペアチェック `mov` 暗黙 `rcx` + `RFLAGS` クローバ＆バリア化により Group 2 の 10,000 回再入 Moving GC ストレスも解消）
- `tests/backend/test_binary_code_size_compression.sh`: `21/21 PASS`
- `tests/backend/test_polyglot_f1_f2.sh`: `PASS=10 FAIL=0`
- `tests/backend/test_c_lib_ffi_e2e.sh`: all 6 groups PASS
- `tests/backend/test_proteus_codegen_preview_wasm_e2e.sh`: all 7 groups PASS
- `check_scheme_no_diff`: `0 diff lines` across 2 Scheme suites
- `verify_markdown_links.py --check` / `bash .githooks/pre-commit`: PASS
