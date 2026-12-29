---
ID: 1325
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] C ホスト主導（Mode 2）共有ランタイム API（proteus_rt_init / proteus_handle_t / exit-frame）＆ ネイティブ --target=obj 直接 (define-export ...) 輸出 (ID: 1325)

## 1. 概要 / Summary
現行の共有ライブラリ輸出（[Issue #1138](./closed/1000-1499/1138-implement-c-abi-shared-library-export-and-ffi-templates.md)）および Phase F3 双方向コールバック基盤（[Issue #1306](./closed/1000-1499/1306-polyglot-driver-unification-wasm32-dual-mode-and-f3-callbacks.md)）では、以下の 2 点が未完となっている。

1. **C ホスト `main()` 主導（Mode 2）共有ランタイム C API が未公開**: [DSN-33-14](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md) で規定された `proteus_rt_init()` / `proteus_rt_shutdown()` / 世代カウンタ付き `proteus_handle_t` / `proteus_handle_release()` / `proteus_last_error_message()` / `exit-frame` スタックウォーク API が外部 C プロジェクト向けヘッダおよびランタイムとして公開されていない（現状の 4,096 スロット世代ハンドル表は統合 Polyglot ビルド内部に閉じている）。
2. **ネイティブ `--target=obj` からの `(define-export ...)` 直接出力が未接続**: [driver.scm](../../src/driver/driver.scm) の `c-lib-target?` 判定が `c-lib` / `shared` / `wasm-via-c` に限定されており、`--target=obj`（x86-64 ELF64 `.o`）および `--target=aarch64-obj`（AArch64 ELF64 `.o`）から外部 C コンパイラ非依存で直接 `(define-export ...)` シンボルと `.h` を生成し、既存の CMake / Make プロジェクトへリンクする経路が欠落している。

本 Issue ではこれら 2 点を実装し、既存 C/C++ アプリケーションおよびプラグイン・組込み環境への Proteus コア組み込みを完結させる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1138 (C ABI 共有ライブラリ輸出 ＆ FFI テンプレート)](./closed/1000-1499/1138-implement-c-abi-shared-library-export-and-ffi-templates.md)
  - [Issue #1306 (Polyglot ドライバ統合 ＆ Phase F3 双方向コールバック)](./closed/1000-1499/1306-polyglot-driver-unification-wasm32-dual-mode-and-f3-callbacks.md)
- 関連・後続 Issue:
  - [Issue #1326 (クロス OS 共有ライブラリ実運用化 ＆ CMake/pkg-config 自動出力)](./1326-cross-os-shared-library-dylib-dll-and-cmake-pkgconfig-export.md)
  - [Issue #1329 (Phase F4: 言語境界越え LIR 最適化 ＆ Shadow Memory 保護)](./1329-polyglot-phase-f4-cross-language-lir-opt-and-shadow-memory.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [export_abi.scm](../../src/backends/common/export_abi.scm)
- [ ] [160c_c_export.scm](../../src/backends/c/160c_c_export.scm)
- [ ] [011_polyglot_ffi.scm](../../src/frontends/scheme/011_polyglot_ffi.scm)
- [ ] [124b_lir_foreign_call.scm](../../src/lir/124b_lir_foreign_call.scm)
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)
- [ ] [144_backend_x86_elf.scm](../../src/backends/x86_64/144_backend_x86_elf.scm)
- [ ] [154_backend_aarch64_elf.scm](../../src/backends/aarch64/154_backend_aarch64_elf.scm)
- [ ] [elf64_builder.scm](../../src/backends/common/elf64_builder.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] `tests/backend/test_native_obj_export_mode2.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1325-c-host-mode2-runtime-and-native-obj-export`

> （`polish-issue` フェーズで詳細化予定）

1. Mode 2 共有ランタイム C API（`proteus_rt_init` / `proteus_rt_shutdown` / `proteus_handle_t` / `proteus_handle_release` / `proteus_last_error_message`）の公開ヘッダ生成仕様を [export_abi.scm](../../src/backends/common/export_abi.scm) に追加し、`#1306` の 4,096 スロット世代ハンドル表・`exit-frame` スタックウォーク・例外バリアと統合する。
2. `proteus export --target=obj`（および `--target=aarch64-obj`）で `(define-export ...)` のネイティブ SysV / AAPCS64 エントリスタブ・シンボル可視性（`STB_GLOBAL` / `STV_DEFAULT` vs 内部シンボル `STB_LOCAL`）・C ヘッダ `.h` を直接出力できるようにする。
3. 外部 C `main()` から Proteus 生成 `.o` を直接リンクし、Moving GC ストレス下で C ↔ Scheme 双方向再入およびハンドル解放・use-after-release 検出（`FFI-HANDLE-002`）を検証する E2E テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 外部 C ホストプログラムが `proteus_rt_init()` 〜 `proteus_rt_shutdown()` および世代カウンタ付き `proteus_handle_t` を用いて Proteus 生成 `.o` / `.so` の Scheme エクスポート関数と双方向コールバックを安全に呼び出せること
- [ ] `proteus export --target=obj` で外部 C コンパイラを使用せずにリンク可能な ELF64 `.o` と対応する `.h` が生成され、既存 Make / CMake ビルドからリンク・実行できること
- [ ] Moving GC ストレスおよび不正・解放済みハンドル（CWE-416）負例テストが 100% PASS すること
- [ ] `make verify_zero_gauche`、`make lint_sexpr`、`make check_scheme_no_diff`、`./bootstrap.sh`（`stage2 == stage3`）がすべて PASS すること
