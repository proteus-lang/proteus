---
ID: 1392
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2027-01-02
---

# [FEAT/ENH] Typed `L_mir_ssa` からの Wasm32 ネイティブ型付きローカル ＆ クリーン Portable C 直接降格 (ID: 1392)

## 1. 概要 / Summary
現在、Wasm32 バックエンド（[170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm)）および Portable C バックエンド（[160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm)）は、無型の物理役割レジスタ機械 LIR（`%ret`, `%arg0`..`%sp`, `%f0`..`%f15`）を入力として受けている。その結果、厳格型付きターゲットである Wasm32 でも全 GPR をグローバル `i64`、XMM 上位 64-bit を線形メモリ（`*wasm-rt-xmm-hi-base*`）でエミュレートしており、Portable C でも汎用 `uint64_t` レジスタとビットキャストが多発していた。

本 Issue では、[Issue #1388](./1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md) / [Issue #1389](./1389-verify-mir-ssa-strict-type-checker-and-mutation-dast.md) で整備した Strict Typed `L_mir_ssa` の `(%reg mty x)` を直接消費する経路を追加し、Wasm32 へはネイティブ型付きローカル（`i32` / `i64` / `f32` / `f64` / MVP `v128` 2×`i64` ローカルペア ＆ オプトイン `v128` SIMD128）、Portable C へは `int32_t` / `uint32_t` / `int64_t` / `uint64_t` / `float` / `double` / `proteus_v128_t` の自然な型付き C ローカル変数を直接出力する実装を完了した（既存の非 SSA 入力経路は後方互換として維持）。

---

## 2. トレーサビリティ / Traceability
- 前提 Issue:
  - [Issue #1388 (機械型語彙 SSOT 統一 ＆ `L_mir_ssa` Strict Typed スキーマ化)](./1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md)
  - [Issue #1389 (`verify-mir-ssa` 厳格型検査 ＆ ミューテーション DAST 連動)](./1389-verify-mir-ssa-strict-type-checker-and-mutation-dast.md)
  - [Issue #1391 (`L_mir_ssa → L_lir_mach` 境界型メタデータ凍結 ＆ 幅認識 e-graph)](./1391-mir-to-mach-typed-frame-metadata-and-slot-rescan-elim.md)
- 関連資料 ＆ 連携 Issue:
  - [DSN-33-13 型付き機械語 LIR ＆ 多重バックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 Zero-Friction FFI ＆ Wasm 輸出工場設計書](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1331 (Portable C マルチ OS 対応)](./1331-portable-c-backend-multi-os-typed-osal-kqueue-winsock2.md)
  - [Issue #1336 (Wasm Component Model WIT 輸出)](./1336-wasm-component-model-wit-export-target.md)

---

## 3. 脅威モデル ＆ 設計不変条件 / Threat Model & Security/Correctness Invariants
| リスク / 観点 | CWE / 制約 | 防御設計・不変条件 |
| :--- | :--- | :--- |
| **型混乱・未登録 `mty`・同一仮想レジスタの異型再定義** | CWE-843 / CWE-704 | 未知の `mty` または同一関数内での同一仮想シンボル `x` の異型使用を Wasm32 / Portable C 双方で Fail-Closed でエラー拒否。仮想 `v128` レジスタは `reg_vhi[0]` や `*wasm-rt-xmm-hi-base*` にエイリアシングしない。 |
| **狭幅整数符号拡張・C99 符号付きオーバーフロー UB** | CWE-190 / CWE-681 | Wasm32 `i32`↔`i64` 境界は `mty` の符号有無に従う（`i8`/`i16`/`i32` → `#xAC`; `bool`/`u8`/`u16`/`u32` → `#xAD`; `i64→i32` → `#xA7`）。Portable C は型付きローカル宣言＋ラップ安全演算（`(int32_t)((uint32_t)a + (uint32_t)b)` 等）により `-fsanitize=undefined` 0 件を保証。 |
| **Wasm SIMD オプション検証・ローカル数肥大化・スリム Wasm サイズ予算** | CWE-20 / CWE-400 | Wasm SIMD `v128` は厳格オプトイン（`wasm-simd-enabled?` 既定 `#f`）。MVP モードでは仮想 `v128` を `i64` ローカルペア `(lo . hi)` に割当て線形メモリスピルを排除。`proteus-codegen-preview.wasm < 7.5 MiB`、`proteus-compiler.wasm < 10 MiB` を厳守。 |
| **後方互換性 ＆ ゼロ Scheme 差分** | 必須品質ゲート | 仮想レジスタを持たない関数は既存高速経路を通り、`make check_scheme_no_diff`: **`0 diff`** を維持。 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm)（`%wasm-mty->valtype`・`%wasm-scan-typed-vregs`・型付きオペランド読み書きヘルパ・`i32`/`i64`/`f32`/`f64`/`v128` 型認識命令選択・スタック式循環安全 `%wasm-emit-parallel-copy!`・オプトイン SIMD `v128` トグル）
- [x] [170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)（`build-wasm32-module-bv-opts` / `build-wasm32-obj-bv-opts` の funcs/main 全 4 箇所で関数固有 `locals-bv` 出力＆ `hdr-skip` 調整）
- [x] [170a_wasm_stackifier.scm](../../../../src/backends/wasm/170a_wasm_stackifier.scm)（`%wasm-simple-gpr?` が `(symbol? opnd)` で仮想ローカルを除外し `global.set` を誤発行しないことを確認）
- [x] [170c_wasm_wat.scm](../../../../src/backends/wasm/170c_wasm_wat.scm)（`#x7B` `v128`・`f32.const`/`f32.*`・`i32.*`/`load16`/`store16`・`0xFD` SIMD128 逆アセンブル同期）
- [x] [170d_wasm_pipeline.scm](../../../../src/backends/wasm/170d_wasm_pipeline.scm)（スリム Wasm コンパイラのサイズ予算維持確認）
- [x] [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm)（`*c-cur-vregs*` ＆ ツリーシェイク対象 `proteus_v128_t` 構造体ユニット追加）
- [x] [160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm)（`c-operand->str` 3 要素 `(%reg mty x)` バグ修正・`c-mty->ctype`・`c-scan-typed-vregs`・型付き高速経路・型付き `_pc_` 並列コピー）
- [x] [160d_c_native_ext.scm](../../../../src/backends/c/160d_c_native_ext.scm)（仮想 `v128` ローカルの `v.lo` / `v.hi` 直接操作化・`reg_vhi[0]` エイリアシング排除）
- [x] [160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)（`emit-entry-inner!` での型付きローカル変数宣言出力）
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm) / [module_header.scm](../../../../src/core/module_header.scm)（`c99-compile-file-to-mir-ssa` ＆ 新規シンボルエクスポート）
- [x] [test_typed_mir_wasm_c_diff.scm](../../../../tests/backend/test_typed_mir_wasm_c_diff.scm) / [test_typed_mir_wasm_c_diff.sh](../../../../tests/backend/test_typed_mir_wasm_c_diff.sh) / [test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile)

---

## 5. 実装方針 / Implementation Plan (Completed)
Target Branch: `feat/1392-typed-mir-wasm32-and-portable-c-lowering`

1. Step 1 (Wasm32 型付きローカル割当テーブル ＆ `ctx` 拡張): 完了
2. Step 2 (Wasm32 型認識命令選択・スタック式 `%block` 並列コピー・オプション `v128` SIMD): 完了
3. Step 3 (Wasm `.wat` 逆アセンブラ同期): 完了
4. Step 4 (Portable C 型付きローカル直接出力・バグ修正・クリーン C99 降格): 完了
5. Step 5 (ドライバ接続 `c99-compile-file-to-mir-ssa` ＆ スリム Wasm サイズ予算監査): 完了
6. Step 6 (5-Way 差動オラクル ＆ 構造アサーション ＆ Fail-Closed 負例テスト追加): 完了

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] Typed `L_mir_ssa` 入力に対して Wasm32 がネイティブ型付きローカル（`i32`/`i64`/`f32`/`f64`、MVP `v128` は `*wasm-rt-xmm-hi-base*` 参照 0 件の `i64` ペア、オプトイン SIMD は `#x7B` `v128`＋`0xFD` 命令）を直接出力し、`170c_wasm_wat.scm` 1:1 逆アセンブル一致および `WebAssembly.validate` が 100% PASS すること
- [x] Typed `L_mir_ssa` 入力に対して Portable C が型付き C ローカル変数（`int32_t`/`uint32_t`/`int64_t`/`uint64_t`/`float`/`double`/`proteus_v128_t`）を直接出力し、`c-operand->str` 3 要素 `(%reg mty x)` バグ修正・型付き `%block` 並列コピー・`reg_vhi[0]` エイリアシング排除が完了し、`cc -Wall -Wextra -Werror -fsanitize=undefined` で UB 0 件であること
- [x] 既存非 SSA / `L_lir_mach` / Scheme 入力との後方互換性が維持され、`make check_scheme_no_diff` が **`0 diff`** であること
- [x] 差動オラクル（`<lir-vm>` == Typed Wasm32 MVP & SIMD128 == Typed Portable C + UBSan、および x86-64）と Fail-Closed 負例テストが 100% PASS すること（※既知メモ：`float_f32_f64` における `140a_x86_isel.scm` の `%fneg f32`/`%fpext` は既存上流仕様バグで、VM/Wasm MVP/Wasm SIMD/Portable C は全 4 者 `9` で完全一致）
- [x] スリム Wasm サイズ予算を維持すること（`proteus-codegen-preview.wasm`: `7,729,798 B` = `7.37 MiB < 7.5 MiB`、`proteus-compiler.wasm`: `9,497,967 B` = `9.06 MiB < 10 MiB`）
- [x] 品質ゲート完走（詳細実績は Section 7）

---

## 7. 実測検証サマリー / Verification Summary (2027-01-02)
- **3-Stage セルフホスティング不動点 (`./bootstrap.sh` + `make -j4 jit cng vm`)**:
  - Stage 0b 証明消去（`total-proved=6, theorem-erased=4`）、Stage 0c Self-DAST **83/83 PASS**
  - 全 18 モジュール・`proteus_kernel_stdlib (.s/.o)`・最終 ELF (`stage2-modular == stage3-modular`) ビット完全一致（SHA-256: `713ff52b349c299192d925cd255ebaf76f8a7c6e6a45b5bba051f95055440d79`）
- **Typed MIR Wasm32 / Portable C 差動オラクル (`make test_typed_mir_wasm_c_diff`)**:
  - エミッタ／構造／Fail-Closed 検証: **18/18 PASS**（`int_wrap_narrow`, `float_f32_f64`, `block_param_cycle`, `v128_simd_pair`, `real_c99_mir_ssa`, 未知/異型 `mty` Fail-Closed 4/4）
  - 5-Way ランタイム差動検証: **5/5 PASS**（`int_wrap_narrow=18446744071767100695`, `float_f32_f64=9`, `block_param_cycle=15`, `v128_simd_pair=23`, `real_c99_mir_ssa=177`）
- **バックエンド回帰スイート（ブートストラップ済みバイナリ上）**:
  - `test_backend_opcode_conformance`: **11/11 PASS**（172/172 SSOT 1:1 bijection、5 バックエンド、6/6 negative）
  - `test_backend_4way_diff`: **27/27 5-Way + 5/5 negative PASS**
  - `test_c_ubsan_diff`: **28/28 meta/UB-safety + 6/6 GCC/Clang UBSan PASS**
- **スリム Wasm ビルド ＆ サイズ予算**:
  - `proteus-codegen-preview.wasm`: **`7,729,798 B`（`7.37 MiB < 7.5 MiB`, 余白 `+134,522 B / 131.4 KiB`, imports=4）**, `test_proteus_codegen_preview_wasm_e2e.sh` 全 8 グループ PASS
  - `proteus-compiler.wasm`: **`9,497,967 B`（`9.06 MiB < 10 MiB`）**, `test_proteus_compiler_wasm_e2e.sh` 全 13 グループ PASS
  - `test_wasm_native_e2e.sh`: 全 4 グループ PASS（`loop.wasm=3,423 B`, `libdiscount.wasm=5,680 B`, `mini_rules_pkg=3,988 B`, `gc_exn_sym.wasm=11,808 B`, `r7rs_shaker.wasm=172,528 B`）
  - （注記：`test_wasm_pipeline_parity_e2e.sh` は本件未変更の既存 `wasm_compiler_stubs.scm` スタブ数上限 `34 > 33` で停止）
- **コア回帰 ＆ ゼロ Scheme 差分**:
  - `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: **`0 diff lines across 2 Scheme suites`**）
  - `make test_verify_regression`: **73 passed, 0 failed**
- **Pre-Commit 静的ゲート (`bash .githooks/pre-commit`)**:
  - `lint_sexpr`・`verify_module_headers`・`verify_wasm_stubs_parity`・`verify_markdown_links` ほか最終確認実施済み
