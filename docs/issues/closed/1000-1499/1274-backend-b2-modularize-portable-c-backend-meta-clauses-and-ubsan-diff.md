---
ID: 1274
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] Backend Phase B2: Portable C バックエンド 4 分割・C99 メタ句対応 ＆ UBSan 差動検証強化 (ID: 1274)

## 1. 概要 / Summary
3,657 行のモノリスとなっていた [160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm) を責務別 4 モジュールへ分割し、C99 メタ句（`weak-fns` / `weak-data` / `aliases` / `top-asm`）出力対応・Wasm-via-C 例外巻き戻し経路の隔離・UB 安全ヘルパー整備（`__builtin_memcpy` 最適化含む）・GCC 13.3 / Clang 18.1 `-fsanitize=undefined` 付き差動検証の拡充を完了した。

### 4 分割構成（`src/backends/c/`）
1. **[160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm)**: モードフラグ／状態セル（`*c-backend-weak-fns*`, `*c-backend-weak-data*` 含む）、**隔離 Wasm-via-C 例外巻き戻しセクション**（`%c-collect-push-handlers`, `%c-emit-wasm-exn-check!`, `%c-emit-wasm-exn-dispatch!`）、ランタイム C ヘッダ／スタブ／定数／`hexp`／`main()` 出力、`PROTEUS_UNUSED`/`PROTEUS_WEAK` 先行定義（`c-hardened-mode?` およびプラットフォームヘルパーより前）、UB 安全ヘルパー（`proteus_sar_u64`, `proteus_idiv_i64`, `proteus_irem_i64`, `__builtin_memcpy` ベース `proteus_load_u64` / `proteus_store_u64`）。
2. **[160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm)**: C99 外部参照解析・レジスタ／オペランド・並列コピー・inline-asm・`emit-c-instruction`（`%shl`/`%shr`/`%sar` `modulo 64` マスク、`%unbox-fixnum`/`%sar` `proteus_sar_u64`、`%idiv` `proteus_idiv_i64`/`proteus_irem_i64`、`%load`/`%store` `proteus_load_u64`/`proteus_store_u64`）・`emit-c-function`（`weak-fns` 非 `static` + `PROTEUS_WEAK`）。
3. **[160c_c_export.scm](../../../../src/backends/c/160c_c_export.scm)**: C ABI ライブラリ＆Wasm-via-C 輸出 `.h` / ラッパー生成。
4. **[160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)**: スリムオーケストレータ（`c99-emit-c-byte-array-with-linkage!`, CWE-94/116 厳密エスケープ `%c-escape-top-asm-str` / `%c-emit-top-asm!`, `%c-emit-aliases!`, 4 セル `guard` 復元付き `emit-c`）。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR・2層 Dialect 分離・ゼロコスト ABI ＆ 多重ターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.5, §6.2, §7）
  - [DSN-33-14 外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場アーキテクチャ設計書](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-50 C99 ↔ Scheme シームレス双方向連携アーキテクチャ設計書](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - 前提完了 Issue:
    - [Issue #1268](1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md)（F0-a）
    - [Issue #1269](1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md)（F0-b）
    - [Issue #1272](1272-backend-b0-fix-test-c-remainder-and-add-lir-opcode-conformance-gate.md)（B0）
    - [Issue #1273](1273-backend-b1-extract-shared-common-driver-parallel-copy-and-data-stubs.md)（B1）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm)（新設）
- [x] [160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm)（新設）
- [x] [160c_c_export.scm](../../../../src/backends/c/160c_c_export.scm)（新設）
- [x] [160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)（スリム化）
- [x] [sources.mk](../../../../mk/sources.mk)（`BACKEND_C_PASSES` 定義・`BACKEND_MULTI_TOOLS_PASSES` / `WASM_CODEGEN_PREVIEW_SRCS` 接続、`WASM_COMPILER_SRCS` / `WASM_CC_SRCS` 無改変）
- [x] [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm)（`backend_driver`/`data_and_stubs`/`export_abi`/`160a..160` 同期）
- [x] [module_header.scm](../../../../src/core/module_header.scm) & [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk), [test_c99.mk](../../../../mk/test_c99.mk), [Makefile](../../../../Makefile)
- [x] [test_c.sh](../../../../tests/runners/test_c.sh)（任意 `UBSAN=1` 対応）
- [x] [test_c_backend_meta_clauses.scm](../../../../tests/backend/test_c_backend_meta_clauses.scm)（新設）
- [x] [test_c_backend_meta_and_ubsan.sh](../../../../tests/backend/test_c_backend_meta_and_ubsan.sh)（新設）
- [x] [README.md](../../../../README.md), [SECURITY.md](../../../../SECURITY.md), [index.html](../../../../site/index.html), [VERIFIED_MANIFEST.md](../../../../benchmarks/VERIFIED_MANIFEST.md), `bin/proteus-boot`（`verify_public_claims.py --sync` 同期）

---

## 4. 検証結果 / Verification Results
Target Branch: `refactor/1274-backend-b2-modularize-portable-c-backend`

| 検証ゲート | 結果 | 詳細 |
| :--- | :---: | :--- |
| `make test_c`（最終 `bin/proteus-boot`） | **PASS** | **143/143**（GCC `-Wall -Wextra -Werror -O2` 警告 0 件） |
| `UBSAN=1 make test_c` | **PASS** | **143/143**（`-fsanitize=undefined -fno-sanitize-recover=all` UB 0 件・警告 0 件） |
| `make test_c_ubsan_diff` | **PASS** | Scheme 単体 **28/28** ＋ GCC 13.3 / Clang 18.1 UBSan 差動＆実機メタ句リンク **6/6**（`nm` weak/alias 確認含む） |
| `make test_c_lib_ffi_e2e` | **PASS** | **6/6**（Python ctypes / Go cgo / Rust FFI / symbol hygiene / modular parity） |
| `make test_wasm_via_c_e2e` | **PASS** | **5/5**（`libdiscount.wasm` **`4,476 B`**［`6,159 B` → `-27%`］, 0 imports, Clang `-Werror` クリーン） |
| `make test_wasm_via_c_runtime_e2e` | **PASS** | **6/6**（`gc_stress.wasm` **`376,025 B < 512 KiB`**, `imports=1`, `tak=1`, VFS/CWE-22, `hexp`, 協調例外） |
| `make test_backend_opcode_conformance` | **PASS** | Scheme **8/8**・Matrix **4/4**（`x86_64 112/117`, `c 108/117`, `wasm 100/117`, `aarch64 96/117` 不変）・`--self-test` **3/3** |
| `make test_backend_common_shared` / `make test_polyglot_dispatch` | **PASS** | **51/51** / **35/35** |
| `make check_scheme_no_diff` | **PASS** | **0 diff lines**（baseline `dbf3089`） |
| `make test_proteus_codegen_preview_wasm_e2e` | **PASS** | **5/5**（`6,920,943 B` / **6.60 MiB < 7.5 MiB**, `imports=4`） |
| `make test_wasm_pipeline_parity_e2e` | **PASS** | **4/4**（`hof 617.16 ms < 750 ms`, `export_abi.scm` / `160_backend_c.scm` 契約確認） |
| `./bootstrap.sh` | **PASS** | `stage2-modular == stage3-modular`、Stage 0c **49/49**、`bin/proteus-boot` SHA-256 `5b8e025f933679bdf972d45a1a3b2eac8368f01da24b98b0751f6ca4daa2f0d6`（`11,099,232 B`） |
| `make -j4 jit cng vm proteus-cc` | **PASS** | 全 4 ネイティブバイナリ正常ビルド |
| `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity` | **PASS** | Zero Gauche・`lint_sexpr` **677** ファイル・`test_lint_sexpr` **27** 件・Traceability **196 `.sld` / 86 `.scm`**・Wasm stubs **17/23/3** + 11 slim passes |
| `python3 scripts/verify_pages_site.py && python3 scripts/verify_public_claims.py --check` | **PASS** | 3 HTML・5 JS・11 アセット、`bin/proteus-boot` SHA-256 `5b8e025f9336...`（`11,099,232 B`） |

### 副次的発見・改善
- **`PROTEUS_UNUSED` 定義順序**: `c-hardened-mode?` ヘルパーが `PROTEUS_UNUSED` 定義より先に出力されていたため、Stage 0c（`test_sast_dast_advanced`）で GCC エラーが発生 → マクロ定義ブロックを先頭へ移動し解消（Stage 0c `49/49`）。
- **Wasm-via-C サイズ最適化**: `proteus_load_u64` / `proteus_store_u64` が `memcpy`（Wasm 下でバイト単位ループマクロ `proteus_wasm_memcpy`）を呼んでいたため `gc_stress.wasm` が `823,566 B` に膨張 → `__builtin_memcpy` 化により **`376,025 B`**、`libdiscount.wasm` も **`4,476 B`** へ縮小。
- **C99 varargs テスト**: `c99_ub_cases.c` で 7 引数 `printf` が Portable C の 5 引数 varargs 転送（`reg_arg1..reg_arg5`）を超過していたため、2 つの `printf` へ分割し、`mul_wrap` 単体一致も検証。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `src/backends/c/` が `160a_c_runtime_header.scm`・`160b_c_isel.scm`・`160c_c_export.scm`・`160_backend_c.scm` の 4 ファイルへ分割され、Wasm-via-C 例外巻き戻しコードが `160a` 内に隔離されていること
- [x] C99 メタ句（`weak-fns` / `weak-data` / `aliases` / `top-asm`）が GCC / Clang 両方で正しく出力・リンク・動作し、空時は余分な出力が 0 行、CWE-116 エスケープおよび非 `static` weak 規則が守られていること
- [x] GCC 13.3 および Clang 18.1 の `-fsanitize=undefined -fno-sanitize-recover=all -Wall -Wextra -Werror` 下で警告 0 件・UB 0 件・出力完全一致を達成していること
- [x] 以下の全品質・回帰・ブートストラップ・Wasm ゲートが PASS すること:
  - [x] `make test_c`（**143/143**）および `UBSAN=1 make test_c`（**143/143**, UB 0 件）
  - [x] `make test_c_ubsan_diff`（**28/28** + **6/6**）
  - [x] `make test_c_lib_ffi_e2e`（**6/6**）
  - [x] `make test_wasm_via_c_e2e`（**5/5**）・`make test_wasm_via_c_runtime_e2e`（**6/6**）
  - [x] `make test_backend_opcode_conformance`（`c 108/117` 不変＋`--self-test` 3/3）
  - [x] `make test_backend_common_shared`（**51/51**）・`make test_polyglot_dispatch`（**35/35**）
  - [x] `make check_scheme_no_diff`（**0 diff**）
  - [x] `make test_proteus_codegen_preview_wasm_e2e`（`6.60 MiB < 7.5 MiB` / `imports=4`）・`make test_wasm_pipeline_parity_e2e`（**4/4**）
  - [x] `./bootstrap.sh`（`stage2-modular == stage3-modular`）・`make -j4 jit cng vm proteus-cc`
  - [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity`
  - [x] `python3 scripts/verify_pages_site.py && python3 scripts/verify_public_claims.py --check`
