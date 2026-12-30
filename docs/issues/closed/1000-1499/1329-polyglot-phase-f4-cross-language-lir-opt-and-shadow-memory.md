---
ID: 1329
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] `DSN-33-14` Phase F4: Scheme↔C99 言語境界越え LIR 最適化（インライン展開・box/unbox 除去）＆ Shadow Memory 保護 (ID: 1329)

## 1. 概要 / Summary

[DSN-33-14](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md) の Phase F1〜F3（[Issue #1306](./1306-polyglot-driver-unification-wasm32-dual-mode-and-f3-callbacks.md) 完了）に続く最終フェーズ **Phase F4** として、Scheme ↔ C99 間の双方向連携における**性能オーバーヘッドの極小化**と**メモリ安全境界の強制**を実現する。

1. **言語境界越え LIR 最適化**: [011_polyglot_ffi.scm](../../../../src/frontends/scheme/011_polyglot_ffi.scm)（L15, L607: `*polyglot-no-callback-syms*`）で `(callback #f)` が静的に証明された小規模 C99 葉関数を共通 LIR 上でインライン展開し、FFI 境界（[124b_lir_foreign_call.scm](../../../../src/lir/124b_lir_foreign_call.scm) L97: `%lir-compile-foreign-call-typed-ex`）の冗長な fixnum/flonum タグ付け・アンボックス（box/unbox）および退避命令を除去する。
2. **Shadow Memory 保護**: Scheme から C99 外部関数へ渡す生ポインタ・スライス（`bv-slice`）に対し、Native x86-64 では `PROT_NONE` ガードページ付きバウンスバッファ＋先頭 64-bit カナリア、Wasm32 では GC セミスペース外の 2 ページ（128 KiB）シャドウリニアメモリ＋前後 64-bit カナリア・インライン境界チェックを `--ffi-shadow-guard` で有効化し、1 バイト OOB 読み書きによる Scheme GC ヒープ破壊（CWE-119 / CWE-787）を即座にトラップする。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1306 (Polyglot ドライバ統合 ＆ Phase F3 双方向コールバック)](./1306-polyglot-driver-unification-wasm32-dual-mode-and-f3-callbacks.md)
- 前提・関連 Issue:
  - [Issue #1325 (Mode 2 共有ランタイム API ＆ ネイティブ `--target=obj` 輸出)](./1325-c-host-mode2-shared-runtime-api-and-native-obj-export.md)

---

## 3. セキュリティ・境界・不変条件 / Security & Invariants

1. **CWE-119 / CWE-787（境界外読み書き・GC ヒープ破壊防止）**: `--ffi-shadow-guard` 有効時は、`bv-slice` の全転送をガードページ／カナリア保護境界に隔離し、戻り時カナリア不一致やガードページアクセスを即座にトラップする。
2. **インライン展開の健全性ガード**: 展開対象は `*polyglot-no-callback-syms*` に登録された `(callback #f)` かつ `(lang c99)`・`<= 32` 実命令・呼出し無し・ループ無し・可変長引数/非負 `%sp` 読み取り無し・グローバル/TLS/データ/コード参照（`%global-addr`, `%c-tls-addr`, `%code-ref`, `%data-addr`, `%string-addr`, `%blockaddr`）無し・`%inline-asm` 無し・`alloca` 無しの純粋葉関数に厳格限定する。
3. **Scheme 単独コード生成不変条件**: 新規パスは統合 Polyglot TU 有効時のみ実行し、`make check_scheme_no_diff`（`0 diff`）を厳守する。
4. **Wasm 予算保護**: 新規 `src/lir/133d7_polyglot_inline.scm` は `LIR_C99_OPT_PASSES` のみに追加し、`WASM_CODEGEN_PREVIEW_SRCS` から除外して `proteus-codegen-preview.wasm < 7.50 MiB` を維持する。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [133d7_polyglot_inline.scm](../../../../src/lir/133d7_polyglot_inline.scm)（新規：クロス言語葉関数インライン・同一ブロック単一定義/単一参照スピル転送・box/unbox 除去パス）
- [x] [sources.mk](../../../../mk/sources.mk)（`LIR_C99_OPT_PASSES` のみに登録）
- [x] [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm) / [module_header.scm](../../../../src/core/module_header.scm)（include & export）
- [x] [export_abi.scm](../../../../src/backends/common/export_abi.scm)（`*ffi-shadow-guard-enabled*` 状態 API）
- [x] [124b_lir_foreign_call.scm](../../../../src/lir/124b_lir_foreign_call.scm)（`--ffi-shadow-guard` 時 `proteus_ffi_shadow_enter`/`exit` フック接続）
- [x] [133d1_c99_inliner.scm](../../../../src/lir/133d1_c99_inliner.scm)（既存 LIR インラインヘルパ再利用）
- [x] [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)（Native `mmap`/`mprotect PROT_NONE` ガードページ＋先頭カナリア `0x50524F5445555331`＋`munmap` スタブ実装）
- [x] [170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm) / [170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm)（Wasm32 2 ページシャドウ領域＋前後カナリア＋C99 関数非 `%sp` メモリアクセス境界チェック・`unreachable` トラップ）
- [x] [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm) / [lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)（C / `<lir-vm>` スタブ配線）
- [x] [driver.scm](../../../../src/driver/driver.scm) / [c_driver.scm](../../../../src/driver/c_driver.scm)（`--ffi-shadow-guard`・`--no-polyglot-inline`・`-v` `[polyglot-f4]` 統計・`--target=vm` 配線）
- [x] [test_polyglot_f4_opt_and_shadow.sh](../../../../tests/c99/test_polyglot_f4_opt_and_shadow.sh)（新規・[test_compiler.mk](../../../../mk/test_compiler.mk)・[Makefile](../../../../Makefile)・[ci.yml](../../../../.github/workflows/ci.yml) 登録）

---

## 5. 実装内容 / Implementation Summary

Target Branch: `feat/1329-polyglot-phase-f4-cross-lang-opt-shadow`

### Phase 1: クロス言語 LIR インライン＆ box/unbox・スピル除去（`src/lir/133d7_polyglot_inline.scm`）
- 統合 Polyglot TU の `sbi-verify-polyglot-no-callback-ex!` 通過後に実行。
- `(lang c99)` かつ `*polyglot-no-callback-syms*` に登録された純粋葉関数（`<= 32` 実命令、呼出・ループ・非負 `%sp` 読取・`%global-addr`/`%c-tls-addr`/`%code-ref`/`%data-addr`/`%string-addr`/`%blockaddr`・`%inline-asm`・`alloca`・ヒープ/Scheme レジスタ書込なし）のみを展開。
- 展開後に局所 fixnum/flonum の `box -> unbox` 相殺、自己代入除去、未使用 `.L_c99_inl_*` ラベル除去、および同一基本ブロック内の単一 store / 単一 load 一時 `%sp` スロット転送（最大 8 命令窓）を実施。

### Phase 2: `--ffi-shadow-guard` Shadow Memory 保護
- **Native x86-64**: `mmap` + 前後 `PROT_NONE` ガードページ（`mprotect`）+ 右寄せバッファ（1 バイト末尾 OOB R/W を即座にハードウェア `SIGSEGV` トラップ）+ 先頭 64-bit カナリア `0x50524F5445555331`（アンダーフロー書込を戻り時 `ud2` トラップ）+ 書き戻し + `munmap`。
- **Wasm32**: GC セミスペース外の 2 ページ（128 KiB）`memory.grow` シャドウ領域、前後 64-bit カナリア（`0x50524F5445555331` / `0x50524F5445555332`）、および C99 関数（`(eq? (lir-decl-explicit-lang fn) 'c99)`）の全非 `%sp` メモリ命令に対する GC セミスペース非重複・シャドウ境界チェック（違反時 `unreachable`、0 imports 維持）。

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] 小規模 C99 葉関数の境界越えインライン＋スピル/box-unbox 除去により、ループ内 FFI オーバーヘッドが削減され、ELF64 / Wasm32（0 imports）で実行結果が完全一致すること
- [x] `--ffi-shadow-guard` 有効時に 1 バイト OOB 読み書きおよびアンダーフロー書込が Native / Wasm32 双方で即座にトラップされ、Scheme GC ヒープ破壊が発生しないこと
- [x] `make check_scheme_no_diff`（`0 diff`）、`make test_polyglot_f1_f2`、`PROTEUS_GC_PROFILE= make test_polyglot_f3_callbacks`、`make test_polyglot_f4_opt_and_shadow`、`./bootstrap.sh`（`stage2 == stage3`）、`bash .githooks/pre-commit` がすべて PASS すること

---

## 7. 検証結果 / Verification Summary

- **3-Stage Bootstrap (`./bootstrap.sh`)**: `stage2 == stage3` ビット完全一致不動点 PASS（Stage 0a Self-SAST 0 violations / Stage 0b Proof Contracts / Stage 0c Self-DAST PASS）。
  - `bin/proteus-boot`: `14,746,056 B` (SHA-256: `94c0b5e0bbe696bf9f8b4c780e6ddc801b02dcc9210bc8b9f5c160ef16e839c4`)
  - `bin/proteus-cc`: `21,710,216 B`
  - `build/proteus-codegen-preview.wasm`: `7,473,886 B` (`7.13 MiB < 7.50 MiB` 予算内、imports=4)
- **品質ゲート**:
  - `bash .githooks/pre-commit`: PASS（Zero Gauche, `lint_sexpr` 759 files, R7RS Traceability, Module Headers, Public Claims, Markdown Links 127 files 0 errors, Pages static, residual check）
  - `SKIP_STATIC_GATES=1 make test_fast`: PASS（`check_scheme_no_diff`: **0 diff** across 2 Scheme suites, baseline `5029c03`）
  - `make test_polyglot_f1_f2`: Unit 16/16 PASS, E2E **PASS=10 FAIL=0**
  - `PROTEUS_GC_PROFILE= make test_polyglot_f3_callbacks`: **PASS=9 FAIL=0**（注: `Makefile:99` の `export PROTEUS_GC_PROFILE ?= compiler` 環境下ではヒープ上限が大きく Group 2 の minor/major GC が発火しないため、未設定プロファイルで実行確認）
  - `make test_polyglot_f4_opt_and_shadow`: **PASS=18 FAIL=0**
    - `[polyglot-f4] eligible-callees=2 sites-inlined=2 box-unbox-eliminated=0 spill-elided=1`
    - 2M FFI ループベンチマーク: `inlined=25.76 ms` vs `baseline=26.50 ms`（parity `7000000`）
    - Native x86-64 `--ffi-shadow-guard`: in-bounds writeback `100 104`, `oob_read` (`rc=139`), `oob_write` (`rc=139`), `underflow_write` (`rc=132`)
    - Wasm32 `--ffi-shadow-guard` (0 imports): in-bounds writeback `44`, `oob_read` / `oob_write` / `underflow_write` (`rc=9`)
    - Non-leaf 負例: 出力 `12 10`, `sites-inlined=0`
    - 備考: `<lir-vm>` 直接 Polyglot 実行は標準ライブラリ helper 未ロード（`__proteus_slow_proteus_fn_num_modulo_a16`）のためスクリプト内で `VM_SKIP`（ELF64 / Wasm32 / `--no-polyglot-inline` の完全一致を検証済み）
  - `make test_proteus_codegen_preview_wasm_e2e`: PASS（all 7 groups verified）
  - `make test_verify_regression`: **73 passed, 0 failed**
