---
ID: 1141
種別: Feature
優先度: Low
ステータス: Closed
---

# [FEAT/ENH] LIR 直接出力ネイティブ Wasm32 バックエンド（src/backends/wasm/）＆ Zero-libc 組み込み向け Cogen DSL パッケージ基盤 (ID: 1141)

## 1. 概要 / Summary
[DSN-33-14 §4.2](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md#42-phase-2-ネイティブ-wasm32-バックエンドsrcbackendswasm) に基づき、`clang` / `gcc` / `wasm-ld` / LLVM 等の外部ツールチェーンに一切依存せず Proteus の `%lir-program` から直接有効な `.wasm`（WebAssembly MVP + sign-ext 等の最小命令集合）バイナリモジュールを出力するネイティブ Wasm32 バックエンド（`src/backends/wasm/`）を実装する。

先行 Issue [#1140](1140-add-wasm32-wasi-export-via-zero-dep-c99-backend.md) で整備した純粋 Scheme バイナリエンコーディング基盤（[wasm_linker.scm](../../../../src/backends/common/wasm_linker.scm) の LEB128・bytevector 操作・セクションラップ群）を再利用し、C ABI 出力面を `--target=wasm-via-c` と **1:1 互換** とする。あわせて [DSN-33-31](../../../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md) および [DSN-33-22](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) と連動し、Direct Cogen で導出した残余コードから Zero-libc ELF バイナリとネイティブ `.wasm` パッケージを一括出力する `--emit-embedded-package <dir>` 基盤を整備する。

---

## 2. トレーサビリティ / Traceability
- 関連設計・要件:
  - [REQ-01 (システム要件定義書)](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 §4.2 (Phase 2: ネイティブ Wasm32 バックエンド)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md#42-phase-2-ネイティブ-wasm32-バックエンドsrcbackendswasm)
  - [DSN-33-13 (型付き機械語 LIR ＆ 多重ターゲットバックエンド)](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-31 (Zero-libc / Freestanding Pure Scheme ベアメタルランタイム)](../../../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [DSN-33-22 (言語ワークベンチ・Direct Cogen)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 前提・先行 Issue（Closed）:
  - [#1135 (`examples/dsl/mini_rules/` ＆ 統一 CLI エントリ)](1135-add-30min-verified-dsl-tutorial-and-unified-cli-entry.md)
  - [#1138 (C ABI ライブラリ輸出工場・`define-export`・`.h` 自動生成)](1138-implement-c-abi-shared-library-export-and-ffi-templates.md)
  - [#1140 (Zero-dep C99 経由 Wasm32/WASI 輸出パイプライン・`wasm_linker.scm`)](1140-add-wasm32-wasi-export-via-zero-dep-c99-backend.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [170a_wasm_stackifier.scm](../../../../src/backends/wasm/170a_wasm_stackifier.scm)（新設：LIR 基本ブロック抽出 ＆ ディスパッチループ型 Stackifier）
- [x] [170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm)（新設：LIR 命令選択・Wasm バイトコード列生成）
- [x] [170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)（新設：線形メモリレイアウト・型/関数/メモリ/グローバル/エクスポート/要素/データ/コード各セクション合成・ファイル出力エントリ）
- [x] [wasm_linker.scm](../../../../src/backends/common/wasm_linker.scm)（既存エンコード補助関数の再利用；変更なし）
- [x] [driver.scm](../../../../src/driver/driver.scm)（`--target=wasm` / `wasm32` エイリアス・ヘルプ表記・`--emit-embedded-package` 配線）
- [x] [sources.mk](../../../../mk/sources.mk)（`BACKEND_MULTI_TOOLS_PASSES` に `src/backends/wasm/` を追加）
- [x] [cogen.scm](../../../../src/workbench/cogen.scm)（`--emit-embedded-package` 向けパッケージ出力補助・マニフェスト生成・`cogen-validate-output-path` 適用）
- [x] [lir_semantics.scm](../../../../src/lir/lir_semantics.scm)（自己ホスティング決定性修正：`make-lir-op-spec-from-clauses` の `procedure?` 判定を `pair?` より前へ移動）
- [x] [test_wasm_native_e2e.sh](../../../../tests/backend/test_wasm_native_e2e.sh)（新設：外部ツールチェーン遮断・`--target=wasm-via-c` パリティ・`mini_rules` パッケージ E2E 検証）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk), [Makefile](../../../../Makefile)（`test_wasm_native_e2e` ターゲット登録）
- [x] [examples/export/wasm/README.md](../../../../examples/export/wasm/README.md)（`--target=wasm` 実行手順の追記）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1141-implement-native-wasm32-backend-and-embedded-dsl-package`

> **自己ホスティング制約**: 追加する全 `.scm` ファイルは `scripts/lint_sexpr.scm` 規約（2 引数 `+` / `*`、`car`/`cdr` 第一級利用禁止、`set!` や `bitwise-*` を避け `quotient`/`modulo`/`ash`/`cons`-box を採用、Zero Gauche 依存）を遵守する。また `BACKEND_MULTI_TOOLS_PASSES` 配下で opt-in とし、既存の Scheme ネイティブコード生成には一切差分を与えない（`make check_scheme_no_diff` 0 diff）。

### 4.1 Wasm32 仮想マシンモデル ＆ 共通バイナリ基盤再利用
- [wasm_linker.scm](../../../../src/backends/common/wasm_linker.scm) の既存プリミティブ（`%wasm-bv-slice`, `%wasm-bv-copy-into!`, `%wasm-bv-concat-list`, `%wasm-bytes->bv`, `%wasm-string->bv`, `%wasm-encode-uleb128`, `%wasm-encode-sleb128`, `%wasm-wrap-section`）を直接再利用する。
- **線形メモリレイアウト（初期 32 ページ = 2 MB、import 0 件、`memory` を export）**:

| アドレス範囲 | サイズ | 用途 |
| :--- | :--- | :--- |
| `[0x00000 .. 0x10000)` | 64 KB | ソフトウェアスタック（`%sp` 初期値 = `64512` = `0xFC00`、下方向成長） |
| `[0x10000 .. 0x20000)` | 64 KB | `.rodata`（リテラル文字列・メタデータ）＆ 静的グローバル領域 |
| `[0x20000 .. 0x60000)` | 256 KB | `proteus_wasm_heap`（`<mod>_wasm_alloc` / `<mod>_wasm_reset` 境界チェック付きバンプアロケータ） |
| `[0x60000 .. mem_end)` | 可変（初期約 1.6 MB） | `scheme_entry` ランタイム用バンプヒープ（`%hp` / `%hlim` 管理、枯渇時は `unreachable` または `memory.grow` 失敗チェック） |

- **抽象レジスタ写像**:
  - [lir_lang.scm](../../../../src/lir/lir_lang.scm) の抽象レジスタ（`%ret`, `%arg0`–`%arg5`, `%tmp0`–`%tmp3`, `%hp`, `%hlim`, `%env`, `%fp`, `%sp`, `%ret8`）をモジュールレベル mutable `i64` グローバル（必要に応じアドレス計算時に `i32.wrap_i64`）へ写像する。
  - `%f0`–`%f15` を mutable `f64` グローバルへ写像する。

### 4.2 Stackifier 制御フロー構造化（`src/backends/wasm/170a_wasm_stackifier.scm`）
- LIR の命令列をラベル境界で基本ブロック `bb_0, bb_1, ..., bb_{n-1}` に分割し、ブロック ID を `i32` 連番に正規化する。
- 可約 CFG・不可約 CFG（任意 `goto` / 相互遷移）の双方を確実に扱うため、関数本体を **単一ディスパッチループ型 State Machine** で構造化する。
- 単一基本ブロックのみの関数では不要なループ／`br_table` を省略し、コードサイズを抑える。
- 末尾呼び出しのスタック確保クロージャ別名衝突を避けるため、1 次式（クロージャサンク不使用）の `dst-begin`/`dst-end` 方式および直接ループ呼出しを採用。

### 4.3 LIR 命令選択 ＆ バイナリセクション出力（`170b_wasm_isel.scm` / `170_backend_wasm.scm`）
- 移動・定数、整数算術・ビット演算、オーバーフロー検知演算、比較・分岐・呼出、`load`/`store`（負オフセットは `i32.add` で実効アドレス計算し memarg offset=0 維持）、浮動小数点（`f64`）、多値返却、静的データ/リロケーションに対応。
- 未対応またはホストアセンブリ専用オペコード遭遇時は黙殺せず明示的なエラーで非ゼロ終了する。
- **2 つのエクスポートモード**: スタンドアロン（`memory`, `scheme_entry`, `proteus_main`）および C ABI ライブラリ（`--target=wasm-via-c` と 1:1 互換、import 0 件）。

### 4.4 統一 CLI 統合（`src/driver/driver.scm` / `mk/sources.mk`）
- `--target=wasm` およびエイリアス `--target=wasm32` を `driver.scm` に追加し、`clang` / `gcc` / `wasm-ld` を一切起動せず `.wasm` を直接出力。
- `--target=wasm-via-c` / `--target=wasm32-via-c` は引き続き完全互換で維持。

### 4.5 Zero-libc 組み込み向け Cogen DSL パッケージ生成（`--emit-embedded-package <dir>`）
- `<name>_residual.scm`, `<name>.elf`, `<name>.wasm`, `<name>.h`, `package.sexp` の 5 成果物を一括生成。

### 4.6 脅威モデルとセキュリティ要件
- CWE-125/787（`proteus_wasm_heap` 負値・アライン溢れ・上限チェック）、CWE-400（バンプヒープ上限 `%hlim` 枯渇時 trap・Cogen fuel/深度上限）、CWE-78/22（外部プロセス生成ゼロ・`cogen-validate-output-path` / `diagnostic-safe-output-path?` による検証）、CWE-190（ULEB128/SLEB128/u32/i64 範囲正規化）を実装・検証。

### 4.7 検証結果サマリー / Verification Results
- **外部ツールチェーン遮断ビルド (`PATH=/nonexistent`)**: `loop.wasm` **1,845 B**（0 imports, `proteus_main() = 4950`, ネイティブ ELF 出力 `4950` と一致）、`--target=wasm32` とバイト完全一致、CWE-22 不正パス拒否を確認。
- **ABI パリティ (`discount_rules.scm`)**: ネイティブ `libdiscount.wasm` **5,861 B**（`--target=wasm-via-c` **332,242 B** 比 **約 56.7 倍小型**）、0 imports、`test_wasm.mjs`（スカラー・`bytes-slice`・`bytes-out`・境界エラー・fuel）および `test_wasi.mjs`（WASI preview1）、負値/過大サイズ `discount_wasm_alloc` 境界チェックがすべて PASS。
- **組み込み DSL パッケージ (`mini_rules`)**: `--emit-embedded-package` により全 5 成果物を生成（`mini_rules.elf`: 495,640 B, `mini_rules.wasm`: **3,883 B**）。`Now` インタプリタ・ELF・Wasm32 間で 5/5 ケース完全一致。
- **自己ホスティング決定性修正 (`lir_semantics.scm`)**: 3-stage bootstrap 検証にて `make-lir-op-spec-from-clauses` の `pair?` 先行判定がクロージャアドレス下位バイト `0x02`（`symbol?` タグ）と衝突し `stage1 == stage3 != stage2` となる 1-in-256 振動を発見。`procedure?`（厳密ヘッダ語 `8`）を `pair?` より前へ移動し解消。
- **3-Stage 固定点 (`./bootstrap.sh`)**: `stage2-modular == stage3-modular` ビット完全一致 PASS（SHA-256: `9d066a29735ca60921f85a642c63830e610f71f5d24e15624537cfdd5089c313`、全 14 モジュール + `proteus_kernel_stdlib.{s,o}`）。
- **回帰・品質ゲート**: `verify_zero_gauche` PASS, `lint_sexpr` PASS (534 files), `test_lint_sexpr` PASS (27/27), `test_r7rs_traceability` PASS (100%), `check_scheme_no_diff` PASS (0 diff vs `7426918`), `make -j4 jit cng vm` PASS, `test_wasm_native_e2e` PASS (3/3), `test_wasm_via_c_e2e` PASS (5/5), `test_c_lib_ffi_e2e` PASS (6/6), `test_fast` PASS (全 3 Tier)。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `src/backends/wasm/{170a_wasm_stackifier,170b_wasm_isel,170_backend_wasm}.scm` が実装され、`mk/sources.mk` の `BACKEND_MULTI_TOOLS_PASSES` に登録されていること。
- [x] `proteus build --target=wasm`（および `--target=wasm32`）が `clang`/`gcc`/`wasm-ld` を一切起動せずに `0 imports` の有効な `.wasm` を生成し、`WebAssembly.validate` を通過すること。
- [x] [discount_rules.scm](../../../../examples/export/discount_rules.scm) で `--target=wasm` が `--target=wasm-via-c` と同一の export ABI および全テストケースの同一戻り値を返し、[test_wasm.mjs](../../../../examples/export/wasm/test_wasm.mjs)・[test_wasi.mjs](../../../../examples/export/wasm/test_wasi.mjs) で PASS すること。
- [x] `--emit-embedded-package <dir>` が [mini_rules](../../../../examples/dsl/mini_rules/rules_interp.scm) に対して `_residual.scm`, `.elf`, `.wasm`, `.h`, `package.sexp` を出力し、`ALLOW=0` / `DROP=1` / `ALERT=2` の全ケースで `Now` / ELF / Wasm32 の結果が一致すること。
- [x] セキュリティ要件（`proteus_wasm_heap` 境界チェック、`cogen-validate-output-path` による出力パス検証、未対応 LIR オペコードの明示エラー終了）が実装・確認されていること。
- [x] [examples/export/wasm/README.md](../../../../examples/export/wasm/README.md) に `--target=wasm` の実行例が追記され、全 `.md` 内のリンクが相対パスのみであること。
- [x] 以下の品質ゲートがすべて PASS すること:
  - [x] `make verify_zero_gauche`
  - [x] `make lint_sexpr` & `make test_lint_sexpr`
  - [x] `make test_r7rs_traceability`
  - [x] `make check_scheme_no_diff`（0 diff）
  - [x] `./bootstrap.sh`（3-stage `stage2 == stage3` ビット完全一致）
  - [x] `make -j4 jit cng vm`
  - [x] `make test_wasm_native_e2e`
  - [x] `make test_wasm_via_c_e2e`
  - [x] `make test_c_lib_ffi_e2e`
  - [x] `make test_fast`
  - [x] `bash .githooks/pre-commit`
