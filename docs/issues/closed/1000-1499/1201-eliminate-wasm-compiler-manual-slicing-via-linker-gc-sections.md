---
ID: 1201
種別: Feature
優先度: Low
ステータス: Closed
完了日: 2026-12-23
---

# [FEAT/ENH] Wasm リンカ `--gc-sections` による `WASM_COMPILER_SRCS` 手動間引き・ダミースタブ群の削減／統合 (ID: 1201)

## 1. 概要 / Summary

[#1198](1198-precompiled-stdlib-wasm-object-and-linker-gc-sections.md)・[#1199](1199-unify-wasm-compile-pipeline-and-slim-browser-driver.md)・[#1200](1200-extract-shared-export-abi-and-desugar-boxing-helpers.md) 完了時点において、以下の 4 点が未整理のまま残っていた。

1. **ブラウザ Wasm 成果物が未 `--gc-sections` ビルド**:
   - `build/proteus-compiler.wasm`（`8,870,480 B`）および `build/proteus-vm.wasm`（`3,143,735 B`）は単一モノリシック `build --target=wasm-js` で出力されており、未到達関数・データ・グローバルが残存していた。
2. **`wasm_linker.scm` のスローパストランポリン到達性バグ**:
   - 単一 TU の `--target=wasm-js-obj` ＋ `--wasm-ld --gc-sections` において、[wasm_linker.scm](../../../../src/backends/common/wasm_linker.scm) の `mark-fn!` が `__proteus_slow_neg` および `__proteus_slow_proteus_fn_num_*_a{8,16}` の実体ターゲットを live マークせず、`unreachable` トラップが発生していた。
3. **`mk/sources.mk` の手動リスト二重管理**:
   - `WASM_COMPILER_BASE_SRCS` / `WASM_COMPILER_FRONTEND_SRCS` / `WASM_COMPILER_LIR_SRCS` および Wasm バックエンド一覧が正本グループとは別に手動列挙されていた。
4. **`wasm_compiler_stubs.scm` の不要スタブ残存（#1200 時点: 126 行 / 80 定義）**:
   - デッドスタブ 49 定義、シャドー重複 5 定義、本体組込み＋`--gc-sections` で撤廃可能な 4 定義（`lir_semantics.scm` / `sbi.scm`）、SSOT 移設可能な 3 定義（`ctfe-*`）が残存していた。

本 Issue では、`wasm_linker.scm` の強定義スローパス到達性エッジを修正（weak stdlib は `needs-numeric-tower?` でゲート維持）したうえで、`make wasm-compiler` / `make wasm-vm` をゼロツールチェーン 2 段階 `--target=wasm-js-obj` ＋ `--wasm-ld --gc-sections` へ切替え、`mk/sources.mk` を `BACKEND_WASM_PASSES` 共有＆`$(filter-out ...)` 宣言的導出へ統一し、[wasm_compiler_stubs.scm](../../../../src/driver/wasm_compiler_stubs.scm) を **126 行（80 定義）→ 34 行（19 定義、#1195 当初 413 行比で -91.8%）** へ削減した。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 先行・関連 Issue:
  - [#1198 (事前コンパイル済み Wasm32 標準ライブラリオブジェクト `stdlib.wasm.o` ＆ 純 Scheme Wasm リンカ関数単位 `--gc-sections`)](1198-precompiled-stdlib-wasm-object-and-linker-gc-sections.md)（Closed）
  - [#1199 (Scheme / Direct Cogen → Wasm32 共通コンパイルパイプラインの抽出 ＆ `wasm_compiler_main.scm` の薄いプロトコル層化)](1199-unify-wasm-compile-pipeline-and-slim-browser-driver.md)（Closed）
  - [#1200 (共通エクスポート ABI / ラベル生成・`set!` ボクシング変換の切り出し ＆ `wasm_compiler_stubs.scm` 重複実装の撤廃)](1200-extract-shared-export-abi-and-desugar-boxing-helpers.md)（Closed）

---

## 3. セキュリティ要件・脅威モデル / Security & Threat Model

- **CWE-682 / CWE-754（デッドコード除去の健全性 / 不正 `unreachable` トラップ防止）**:
  - `wasm-link-objects-bv` の `mark-fn!` は、`__proteus_slow_neg` → `proteus_fn_num_` および `__proteus_slow_<nm>_a{8,16}` → `<nm>` の到達エッジを追跡し、`def-ht` 内の強定義（`weak? == #f`）を必ず live マークする。一方、weak stdlib（`proteus_stdlib.wasm.o`）の数値タワー定義は引き続き `needs-numeric-tower?` でゲートされ、fixnum 専用プログラム（`rules_eval.wasm` / `hof.wasm`）の肥大化を防ぐ。
- **CWE-22 / CWE-125 / CWE-400 / CWE-787（リンカ入力安全性 ＆ ゼロ FS 境界）**:
  - `wasm-link-objects-files!` の CWE-22 パストラバーサル防御・リロケーション境界検査・`16 MiB` rodata / `256` TU 上限を維持。`src/core/sbi.scm` を組込んでも `proteus-compiler.wasm` / `proteus-vm.wasm` 双方のインポート面は厳密に **4 インポート** を維持し、未到達 FS 関数は `--gc-sections` で除去される。
- **サイズ・性能・セルフホスティング不変性**:
  - `build/proteus-compiler.wasm` **`8,789,617 B`**（8.38 MiB `< 8.8 MiB`、`-80,863 B` vs `#1200`）
  - `build/proteus-vm.wasm` **`3,037,182 B`**（2.90 MiB `≤ 3.15 MiB`、`-106,553 B` vs `#1200`）
  - `site/playground-assets/` **`14 MiB`**（`< 16 MiB`）、`rules_eval.wasm` **`85,219 B`**（完全不変）
  - Playground 全 10 スニペット `< 500 ms`（`hof` `490.19 ms` / `parity` `453.35 ms` / `473.04 ms`）

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [src/backends/common/wasm_linker.scm](../../../../src/backends/common/wasm_linker.scm)（`mark-fn!` / `mark-user-fn!` での強定義スローパス実体ターゲット live マーク追加、未使用 `used-num-slow-box` 削除）
- [x] [src/core/helpers.scm](../../../../src/core/helpers.scm)（依存ゼロの `ctfe-bitwise-bound` / `ctfe-bitwise-and` / `ctfe-bitwise-ior` / `ctfe-bitwise-not` / `ctfe-bitwise-xor` / `ctfe-arithmetic-shift` 6 関数を受入）
- [x] [src/core/eval_in_language.scm](../../../../src/core/eval_in_language.scm)（上記 6 関数を `helpers.scm` へ移設し重複削除）
- [x] [src/core/module_header.scm](../../../../src/core/module_header.scm)（`ctfe-bitwise-*` / `ctfe-arithmetic-shift` 6 関数を公開登録）
- [x] [src/driver/wasm_compiler_stubs.scm](../../../../src/driver/wasm_compiler_stubs.scm)（126 行 / 80 定義 → **34 行 / 19 定義**。デッド・シャドー・`lir_semantics`・`sbi`・`ctfe-*` を全削除し最小機能ゲートフック 19 定義のみ残置）
- [x] [mk/sources.mk](../../../../mk/sources.mk)（`BACKEND_WASM_PASSES` 新設、`WASM_COMPILER_BASE_SRCS`［`src/lir/lir_semantics.scm` / `src/core/sbi.scm` を含む］・`WASM_COMPILER_FRONTEND_SRCS`・`WASM_COMPILER_LIR_SRCS` を `$(filter-out ...)` で宣言的導出）
- [x] [mk/build.mk](../../../../mk/build.mk)（`build/proteus-compiler.wasm` / `build/proteus-vm.wasm` をゼロツールチェーン 2 段階 `--target=wasm-js-obj` ＋ `--wasm-ld --gc-sections` へ切替）
- [x] [scripts/build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)（再ビルド確認・`site/playground-assets/` `14 MiB`）
- [x] [tests/backend/test_wasm_linker_gc_sections_e2e.sh](../../../../tests/backend/test_wasm_linker_gc_sections_e2e.sh)（Group `[7/7]` 単一 TU `--gc-sections` スローパス数値回帰テスト追加）
- [x] [tests/backend/test_wasm_pipeline_parity_e2e.sh](../../../../tests/backend/test_wasm_pipeline_parity_e2e.sh)（`#1201` 静的契約検証・サイズ上限・厳密に 4 インポート検証追加）

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1201-eliminate-wasm-compiler-manual-slicing-via-linker-gc-sections`

1. **`wasm_linker.scm` のスローパス数値トランポリン到達性修正**: `mark-user-fn!` ヘルパを分離し、`__proteus_slow_neg` / `__proteus_slow_proteus_fn_num_*_a{8,16}` の実体ターゲットが強定義（`weak? == #f`）の場合のみ live マークした。
2. **`ctfe-bitwise-*` / `ctfe-arithmetic-shift` 6 関数の SSOT 移設**: `eval_in_language.scm` から `helpers.scm` へ移設し、`module_header.scm` に公開登録した。
3. **`mk/sources.mk` の宣言的導出化**: `BACKEND_WASM_PASSES` を新設し、`WASM_COMPILER_BASE_SRCS`（`lir_semantics.scm` / `sbi.scm` を含む）・`WASM_COMPILER_FRONTEND_SRCS`・`WASM_COMPILER_LIR_SRCS` を `$(filter-out ...)` で導出した。
4. **`wasm_compiler_stubs.scm` の大幅削減**: **126 行 / 80 定義 → 34 行 / 19 定義**（`#1195` 当初 413 行比 **-91.8%**）。
5. **`mk/build.mk` の 2 段階 `--target=wasm-js-obj` ＋ `--wasm-ld --gc-sections` 切替 ＆ 資産再ビルド**: `proteus-compiler.wasm` / `proteus-vm.wasm` 双方で有効化。
6. **回帰テスト・静的契約テスト拡張**: `test_wasm_linker_gc_sections_e2e.sh` Group `[7/7]`（自己完結単一 TU `--nostdlib`、`__proteus_slow_proteus_fn_num_plus_a16` ＆ `__proteus_slow_neg` 両経路、`rc=32`、デッド関数除去）および `test_wasm_pipeline_parity_e2e.sh` の契約・4 インポート検証を追加。
7. **全品質ゲート・回帰・不動点検証**: 下記 Section 7 の通り全項目 PASS。

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] [wasm_linker.scm](../../../../src/backends/common/wasm_linker.scm) が `__proteus_slow_neg` および `__proteus_slow_proteus_fn_num_*_a{8,16}` の強定義実体ターゲットを live マークし、単一 TU `--gc-sections` でトラップ無しに動作すること（`test_wasm_linker_gc_sections_e2e` Group `[7/7]` 検証済み）。
- [x] `ctfe-bitwise-bound` / `ctfe-bitwise-and` / `ctfe-bitwise-ior` / `ctfe-bitwise-not` / `ctfe-bitwise-xor` / `ctfe-arithmetic-shift` が [helpers.scm](../../../../src/core/helpers.scm) へ SSOT 移設され、[eval_in_language.scm](../../../../src/core/eval_in_language.scm) からの重複が削除されていること。
- [x] [mk/sources.mk](../../../../mk/sources.mk) が `BACKEND_WASM_PASSES` を共有し、`WASM_COMPILER_BASE_SRCS`（`src/lir/lir_semantics.scm` / `src/core/sbi.scm` を含む）・`WASM_COMPILER_FRONTEND_SRCS`・`WASM_COMPILER_LIR_SRCS` を `$(filter-out ...)` により宣言的導出していること。
- [x] [wasm_compiler_stubs.scm](../../../../src/driver/wasm_compiler_stubs.scm) が **45 行以下かつ 20 定義以下**（実測 **34 行 / 19 定義**）へ削減されていること。
- [x] [mk/build.mk](../../../../mk/build.mk) の `build/proteus-compiler.wasm` および `build/proteus-vm.wasm` がゼロツールチェーン 2 段階 `--target=wasm-js-obj` ＋ `--wasm-ld --gc-sections` でビルドされ、双方が厳密に 4 インポート・サイズ予算内（`8,789,617 B < 8.8 MiB`, `3,037,182 B <= 3.15 MiB`, `site/playground-assets/ 14 MiB < 16 MiB`）・Playground `hof < 500 ms` を満たすこと。
- [x] `test_wasm_pipeline_parity_e2e` を含む Wasm / Playground 全 9 スイート、`verify_pages_site.py`、`test_passes`、`test_c`、`test_r7rs_aot`（923/923）、`test_r7rs_jit_cng`（923/923×4）、`test_interp_profiles`、`check_scheme_no_diff`（0 差分）、`./bootstrap.sh`（`stage2 == stage3` SHA-256 完全一致）、`test_fast`、`test_verify_regression`、`verify_public_claims`、`verify_zero_gauche`、`lint_sexpr`、`test_lint_sexpr`、`test_r7rs_traceability`、および `bash .githooks/pre-commit` がすべて PASS すること。

---

## 7. 検証結果サマリー / Verification Results

- **コード削減・サイズ・性能**:
  - `src/driver/wasm_compiler_stubs.scm`: **126 行 / 80 定義 → 34 行 / 19 定義**（-73.0% / -76.3%、`#1195` 当初 413 行比 **-91.8%**）
  - `build/proteus-compiler.wasm`: **`8,870,480 B` → `8,789,617 B`**（**-80,863 B**, 8.38 MiB `< 8.8 MiB`, **4 imports**）
  - `build/proteus-vm.wasm`: **`3,143,735 B` → `3,037,182 B`**（**-106,553 B**, 2.90 MiB `≤ 3.15 MiB`, **4 imports**）
  - `site/playground-assets/rules_eval.wasm`: **`85,219 B`**（完全不変）
  - `site/playground-assets/`: **`14 MiB`**（`< 16 MiB`）
  - `test_wasm_pipeline_parity_e2e`: **4/4 PASS**（`hof=473.04 ms < 500 ms`）
  - `test_wasm_linker_gc_sections_e2e`: **7/7 PASS**（`hof.wasm` `246,739 B`, SHA-256 `8a1977dfb2177f569c0031db6e628f6f8d92ec5e9d4393f721cddfc0956bb1a3`, CLI `hof` `96.5 ms` vs `1,614.4 ms` = **16.73×**, Group `[7/7]` `2,396 B obj -> 6,631 B wasm, rc=32, 0 traps`）
  - `test_proteus_compiler_wasm_e2e`: **8/8 PASS**（全 10 スニペット `< 500 ms`: `add` `42.33 ms`, `fib` `488.78 ms`, `closure` `452.22 ms`, `hof` **`490.19 ms`**, `qsort` `465.94 ms`, `tak` `448.38 ms`, `macro` `449.91 ms`, `library` `452.61 ms`, `tower` `455.98 ms`, `guard` `459.01 ms`）
- **静的・トレーサビリティ・回帰・不動点ゲート**:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`: **PASS**（545 ファイル, `test_lint_sexpr` 27/27, 168 `.sld` / 67 `.scm`）
  - `test_wasm_js_e2e` 4/4・`test_wasm_native_e2e` 4/4・`test_wasm_via_c_e2e` 5/5・`test_wasm_via_c_runtime_e2e` 6/6・`test_proteus_vm_wasm_e2e` 7/7・`test_playground_site_e2e` 4/4（DOM ID `90/90`, HTTP 200×17）・`verify_pages_site.py`: **全 PASS**
  - `make test_passes`（`1048/1048`）・`make test_c`・`make test_r7rs_aot`（`923/923`）・`make test_r7rs_jit_cng`（`923/923×4`）・`make test_interp_profiles`・`make check_scheme_no_diff`（**0 差分**, baseline `92d11d1`）・`make test_fast`（`1048/1048`, PCH `28/28`, Runtime `27/27`, In-Memory `6/6`）・`make test_verify_regression`（`73/73`）: **全 PASS**
  - `./bootstrap.sh`: `stage2-modular == stage3-modular` 全 14 モジュール・`proteus_kernel_stdlib`（`.s`/`.o`）・最終 ELF ビット完全一致（SHA-256: `c894670b856f260ce5688e3b5d9c6e55a007315f71dcf4c9b7e4cccd095498c0`）
  - `make verify_public_claims`・`bash .githooks/pre-commit`: **全 PASS**
