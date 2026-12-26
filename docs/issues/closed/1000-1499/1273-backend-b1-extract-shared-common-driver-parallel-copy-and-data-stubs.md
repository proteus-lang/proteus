---
ID: 1273
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] Backend Phase B1: `src/backends/common/` への共通ドライバ・並列コピー・静的データ／スタブ SSOT 抽出 (ID: 1273)

## 1. 概要 / Summary
x86-64・AArch64・Portable C・Wasm32 の各バックエンドに重複実装されていた以下 4 つの横断インフラを [src/backends/common/](../../../../src/backends/common/) および [lir_parallel_move.scm](../../../../src/lir/lir_parallel_move.scm) へ抽出・統一した。

1. **ブロックパラメータ表＆スキャナ**:
   - `*x86-block-params*`（[140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm)）、`*arm-block-params*`（[150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm)）、`*c-block-params*`（[160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)）を `backend_driver.scm` へ集約。
2. **`%lir-program` / `%asm-program` 句抽出・関数検索・例外安全モード切替**:
   - `x86-with-fn-gc-mode`・`arm-with-fn-c-tu`・`c-with-fn-c-tu` を `backend-with-box-state` / `backend-with-fn-c-tu` / `backend-with-fn-gc-mode` へ統一（CWE-703 / CWE-755）。
   - `backend-program-clause-val`・`backend-program-extra-clauses`・`backend-program-has-fn?`・`backend-collect-c99-fn-syms` へ集約。
3. **並列コピー計画ボイラープレート統一 ＆ AArch64 レジスタエイリアス欠陥解消**:
   - 4 バックエンドの `(pairs -> lir-parallel-move-plan)` を `lir-parallel-copy-plan-for-params` へ統一。
   - [lir_parallel_move.scm](../../../../src/lir/lir_parallel_move.scm) に AArch64 物理レジスタ（`x0..x30` / `w0..w30` / `d0..d31` / `sp`）認識・ファミリーエイリアス判定・スクラッチプール `*lir-pmov-arm-gpr-scratch-pool*`（`'(x17 x16 x15 x14 x13 x12)`、`x11`・`sp` 除外）・`*lir-pmov-arm-fpr-scratch-pool*` を追加。
   - AArch64 側 `arm-pmov-canon-loc` により `%tmp1`→`x11`・`%ret`/`%arg0`→`x0`・`%tmp2`/`%hp`→`x19` 等の仮想→物理写像を計画前に適用し、`x11` 破壊リスクを解消（CWE-682 / CWE-787）。
4. **静的データ直列化 ＆ `__proteus_slow_*` スタブカタログ SSOT**:
   - 13 要素の数値ランタイム関数リスト・5 要素の述語関数リスト・27 要素の `__proteus_slow_*` スタブ名リスト（6 箇所重複）を `data_and_stubs.scm` へ集約。
   - `.L_c99_fp` RO/RW/BSS 分割・生バイト文字列ヘルパー・パラメータ化 GAS チャンク出力（`word-dir` で `.quad` / `.xword` 切替、`zero` 境界検査・バイト `modulo 256` マスク［CWE-20］）を x86-64 / AArch64 間で共有。
   - `c99-flatten-data-chunks` は [export_abi.scm](../../../../src/backends/common/export_abi.scm) に残置し、[test_wasm_pipeline_parity_e2e.sh](../../../../tests/backend/test_wasm_pipeline_parity_e2e.sh) の不変条件を維持。

### 非対象境界 / Non-Goals
- ISA 固有の命令選択本体、レジスタ・アドレッシング制約、およびターゲット固有 Peephole 規則は各バックエンドに保持した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR・2層 Dialect 分離・ゼロコスト ABI ＆ 多重ターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.5, §7）
  - [DSN-33-50 C99 ↔ Scheme シームレス双方向連携アーキテクチャ設計書](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - 前提完了 Issue:
    - [Issue #1268](1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md)（F0-a）
    - [Issue #1269](1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md)（F0-b）
    - [Issue #1272](1272-backend-b0-fix-test-c-remainder-and-add-lir-opcode-conformance-gate.md)（B0）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [backend_driver.scm](../../../../src/backends/common/backend_driver.scm)（新設）
- [x] [data_and_stubs.scm](../../../../src/backends/common/data_and_stubs.scm)（新設）
- [x] [lir_parallel_move.scm](../../../../src/lir/lir_parallel_move.scm)
- [x] [140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm)
- [x] [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm)
- [x] [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)
- [x] [142_backend_x86_freestanding.scm](../../../../src/backends/x86_64/142_backend_x86_freestanding.scm)
- [x] [150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm)
- [x] [160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)
- [x] [170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)
- [x] [170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm)
- [x] [sources.mk](../../../../mk/sources.mk)（`BACKEND_COMMON_SRCS` 定義、`BACKEND_X86_CODEGEN_PASSES` & `WASM_COMPILER_SRCS` 接続、`WASM_CC_SRCS` 無改変）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) & [Makefile](../../../../Makefile)（`test_backend_common_shared` 登録）
- [x] [module_header.scm](../../../../src/core/module_header.scm) & [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
- [x] [test_backend_common_shared.scm](../../../../tests/backend/test_backend_common_shared.scm)（新設）
- [x] [test_parallel_move_resolver.scm](../../../../tests/lir/test_parallel_move_resolver.scm)（Group 5 追加）
- [x] [README.md](../../../../README.md), [SECURITY.md](../../../../SECURITY.md), [index.html](../../../../site/index.html), [VERIFIED_MANIFEST.md](../../../../benchmarks/VERIFIED_MANIFEST.md), `bin/proteus-boot`（`verify_public_claims.py --sync` 同期）

---

## 4. 検証結果 / Verification Results
Target Branch: `refactor/1273-backend-b1-shared-common-driver-and-stubs`

| 検証ゲート | 結果 | 詳細 |
| :--- | :---: | :--- |
| `make test_backend_common_shared` | **PASS** | **51/51**（ブロックパラメータ・例外復元・句抽出・カタログ 13/5/27・RO/RW/BSS・`.quad`/`.xword`・AArch64 `x11` 非破壊） |
| `make test_parallel_move_resolver` | **PASS** | **50/50**（Group 5 AArch64 `x0`/`w0` エイリアス・`x11`/`sp` 除外・`d0<->d1`・`sp` 拒否含む） |
| `make check_scheme_no_diff` | **PASS** | **0 diff lines**（baseline `8787eb3`） |
| `make test_backend_opcode_conformance` | **PASS** | Scheme **8/8**・Matrix **4/4**（`x86_64 112/117`, `c 108/117`, `wasm 100/117`, `aarch64 96/117`）・`--self-test` **3/3** |
| `./bootstrap.sh` | **PASS** | `stage2-modular == stage3-modular`、Stage 0c **49/49**、`bin/proteus-boot` SHA-256 `1d5d33f83246b20458232a70411141a3dc87d3db916806c49677107921425ea0`（`11,114,112 B`） |
| `make -j4 jit cng vm proteus-cc` | **PASS** | 全 4 ネイティブバイナリ正常ビルド |
| `make test_c` | **PASS** | **143/143**（GCC `-Wall -Wextra -Werror -O2` 警告 0 件） |
| `make test_aarch64` | **PASS** | **65/65** |
| `make test_polyglot_dispatch` | **PASS** | **35/35** |
| Nanopass スイート | **PASS\*** | Pass 000〜133 全件 PASS・Pass 141（**20/20**）・142（**8/8**）・143（**49/49**）・150（**24/24**）・160（**19/19**）・`test_extern_symbols`（**15/15**）PASS（\*Pass 140 `inline_asm_fn opts out and retains per-call sub rsp, 24` 1 件は `#1243` / `953b891` 由来の既知不整合） |
| `make test_proteus_compiler_wasm_e2e` | **PASS** | **12/12**（`proteus-compiler.wasm` `9,632,652 B` / **9.19 MiB < 10 MiB**, `imports=4`） |
| `make test_proteus_codegen_preview_wasm_e2e` | **PASS** | **5/5**（`proteus-codegen-preview.wasm` `6,909,050 B` / **6.59 MiB < 7.5 MiB**, `imports=4`） |
| `make test_wasm_pipeline_parity_e2e` | **PASS** | **4/4**（`hof 633.91 ms < 750 ms`、`export_abi.scm` / `160_backend_c.scm` 契約確認） |
| `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity` | **PASS** | Zero Gauche・`lint_sexpr` **674** ファイル・`test_lint_sexpr` **27** 件・Traceability **196 `.sld` / 86 `.scm`**・Wasm stubs **17/23/3** + 11 slim passes |
| `python3 scripts/verify_pages_site.py && python3 scripts/verify_public_claims.py --check` | **PASS** | 3 HTML・5 JS・11 アセット、`bin/proteus-boot` SHA-256 `1d5d33f83246...`（`11,114,112 B`） |

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `src/backends/common/backend_driver.scm`・`src/backends/common/data_and_stubs.scm` が新設され、x86-64 / AArch64 / C / Wasm32 の該当重複実装（数値/スタブリスト 6 箇所、ブロックパラメータ表 3 箇所、`with-fn-*` 3 箇所、並列コピー計画 4 箇所、GAS データチャンク出力 2 箇所）が SSOT 化されていること
- [x] `c99-flatten-data-chunks` が [export_abi.scm](../../../../src/backends/common/export_abi.scm) に維持され、`WASM_CC_SRCS` が無改変であること
- [x] `make test_backend_common_shared` および拡充済み `make test_parallel_move_resolver`（AArch64 エイリアス/`x11` 非破壊/`sp` 禁止含む）が 100% PASS すること
- [x] 以下の全品質・回帰・ブートストラップ・Wasm ゲートが PASS すること:
  - [x] `make check_scheme_no_diff`（**0 diff**）
  - [x] `make test_backend_opcode_conformance`（`x86_64 112/117`, `c 108/117`, `wasm 100/117`, `aarch64 96/117` 不変＋`--self-test` 3/3）
  - [x] `make test_c`（**143/143**, GCC `-Werror` 警告 0 件）
  - [x] `make test_aarch64` / `make test_polyglot_dispatch`（**35/35**）
  - [x] Pass 000〜133 ＆ 141〜160 ＆ `test_extern_symbols`（Pass 140 `inline_asm_fn` 1 件は `#1243`/`953b891` 既知不整合）
  - [x] Wasm パリティ・予算（`proteus-compiler.wasm` `9.19 MiB < 10 MiB` / 4 imports、`proteus-codegen-preview.wasm` `6.59 MiB < 7.5 MiB` / 4 imports）: `test_proteus_compiler_wasm_e2e` / `test_proteus_codegen_preview_wasm_e2e` / `test_wasm_pipeline_parity_e2e` / `verify_wasm_stubs_parity`
  - [x] `./bootstrap.sh`（`stage2-modular == stage3-modular`）・`make -j4 jit cng vm proteus-cc`
  - [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`
  - [x] `python3 scripts/verify_pages_site.py && python3 scripts/verify_public_claims.py --check`
