---
ID: 1326
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] クロス OS 共有ライブラリ実運用化（macOS `.dylib` / Windows `.dll` 生成修正）＆ CMake / `pkg-config` ビルド定義自動出力 (ID: 1326)

## 1. 概要 / Summary

現行の共有ライブラリ生成パス（[driver.scm](../../../src/driver/driver.scm)）には、クロス OS 実運用上の以下の課題が存在していた。

1. **OS 依存共有ライブラリフラグの未分岐**: 拡張子 `.dylib` を `'shared` ターゲットと推定する実装がある一方、実際のリンク呼出しは `(list cc-bin "-fPIC" "-shared" "-fvisibility=hidden" "-O2" "-std=c99" "-o" cli-out-file c-path "-lm")` を固定発行しており、macOS での `-dynamiclib -install_name @rpath/<name>.dylib` や、Windows (MinGW/Clang) での `.dll`＋インポートライブラリ（`--out-implib` / `.def`）・`-fPIC`/`-lm` 除外に対応していなかった。また [160c_c_export.scm](../../../src/backends/c/160c_c_export.scm) の `PROTEUS_API` マクロは `_WIN32` 上で常に `__declspec(dllexport)` を出力しており、利用者側での `__declspec(dllimport)` 切替（`PROTEUS_BUILD_DLL`）が未整備であった。
2. **シンボルバージョニングおよび既存ビルドシステム統合の欠如**: Linux `.so` の `-Wl,-soname,...` / リンカバージョンスクリプト（`*.map`）、および既存 C/C++ プロジェクトへ数行で組み込むための `Proteus<Mod>Config.cmake`・`<mod>.pc`（`pkg-config`）自動出力機能が未整備であった。

本 Issue では `.so` / `.dylib` / `.dll` の各 OS 標準規約に準拠した共有ライブラリ出力と、CMake / `pkg-config` ビルドファイル自動生成を実装し、既存システムへの導入障壁を最小化した。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1138 (C ABI 共有ライブラリ輸出 ＆ FFI テンプレート)](./1138-implement-c-abi-shared-library-export-and-ffi-templates.md)
  - [examples/export/README.md](../../../examples/export/README.md)
- 関連 Issue:
  - [Issue #1325 (Mode 2 共有ランタイム API ＆ ネイティブ `--target=obj` 輸出)](./1325-c-host-mode2-shared-runtime-api-and-native-obj-export.md)
  - [Issue #1327 (`export_abi.scm` SSOT からの多言語型付きバインディング自動生成)](../../1327-export-abi-typed-bindings-generator-python-rust-go-cpp.md)

---

## 3. セキュリティ・境界・不変条件 / Security & Invariants

1. **CWE-78（OS コマンドインジェクション防止）**: リンカ・コンパイラ・`ln` 呼出しは常に `process-exec` による直接 `argv` リスト渡しとし、`/bin/sh -c` を一切経由しない。
2. **CWE-20（許可リスト入力検証）**: `--target-os=` は `{linux, macos, windows}`、`--emit-build-files=` は `{cmake, pkgconfig}` の CSV のみ許可し、未知値・空セグメントは Fail-Closed で拒否する。
3. **CWE-22 / CWE-78（パストラバーサル＆メタ文字防止）**: 出力 `.so`/`.dylib`/`.dll`/`.map`/`.def`/`.dll.a`/`.h`/`Proteus<Mod>Config.cmake`/`<mod>.pc` の全パスを `%driver-safe-export-path?`（`diagnostic-safe-output-path?` + `batch-safe-path?` + 引用符拒否）で検証する。
4. **識別子サニタイズ**: SONAME・CMake ターゲット名・`pkg-config` 名・バージョンスクリプトのシンボル名はすべて `%c-export-sanitize-ident` で正規化する。
5. **Wasm 予算・既存回帰不変条件**: ビルドファイル生成・OS 分岐はドライバ側（[driver.scm](../../../src/driver/driver.scm)）に閉じ、`proteus-codegen-preview.wasm` は `7,469,544 B`（`7.12 MiB < 7.50 MiB`）を維持。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [driver.scm](../../../src/driver/driver.scm)（`--target-os=`, `--emit-build-files=`, `.dll` ターゲット推定／stem、OS 別 `process-exec` argv 構築、無名 `.map` / SONAME symlink / CMake / `.pc` 出力、CWE-20/22/78 検証）
- [x] [export_abi.scm](../../../src/backends/common/export_abi.scm)（`export-abi-public-c-symbols` 公開シンボル一覧ヘルパ）
- [x] [module_header.scm](../../../src/core/module_header.scm)（`export-abi-public-c-symbols` エクスポート追加）
- [x] [160a_c_runtime_header.scm](../../../src/backends/c/160a_c_runtime_header.scm) / [160c_c_export.scm](../../../src/backends/c/160c_c_export.scm) / [native_obj_export.scm](../../../src/backends/common/native_obj_export.scm)（`PROTEUS_BUILD_DLL` による `dllexport`/`dllimport` 切替）
- [x] [examples/export/README.md](../../../examples/export/README.md)（クロス OS 輸出・CMake / `pkg-config` 利用手順追記）
- [x] [test_compiler.mk](../../../mk/test_compiler.mk) / [Makefile](../../../Makefile) / [ci.yml](../../../.github/workflows/ci.yml)（`test_shared_lib_packaging` 登録・CI 接続）
- [x] [test_shared_lib_packaging.sh](../../../tests/backend/test_shared_lib_packaging.sh)（新規 6 グループ E2E）

---

## 5. 実装内容と検証結果 / Implementation & Verification

Target Branch: `feat/1326-cross-os-shared-lib-and-cmake-pkgconfig`

1. **OS 別共有ライブラリリンク分岐**:
   - `--target-os=linux|macos|windows`（未指定時は `.so`/`.dylib`/`.dll` 拡張子 → ホスト OS 推定）。`resolve-default-target` および `%driver-export-stem` に `.dll` を追加。
   - **Linux (`.so`)**: `-fPIC -shared -fvisibility=hidden -Wl,-soname,lib<mod>.so.0 -Wl,--version-script=<stem>.map -O2 -std=c99 -o <out> <c> -lm`。`<stem>.map` は無名バージョンスクリプト（`{ global: ...; local: *; };`）を採用し、`PROTEUS_ABI_0` ノードシンボルが `.dynsym` に混入しないよう制御。リンク成功後に `lib<mod>.so.0 -> <base>` シンボリックリンクを `process-exec` 経由で生成。
   - **macOS (`.dylib`)**: `-dynamiclib -fvisibility=hidden -install_name @rpath/<file> -O2 -std=c99 -o <out> <c>`（`-shared`・`-Wl,-soname`・`-lm` 非出力）。
   - **Windows (`.dll`)**: `-shared -O2 -std=c99 -DPROTEUS_BUILD_DLL -Wl,--out-implib,<stem>.dll.a -Wl,--output-def,<stem>.def -o <out> <c>`（`-fPIC`・`-lm` 除外）。
2. **`PROTEUS_BUILD_DLL` 切替**:
   - [160c_c_export.scm](../../../src/backends/c/160c_c_export.scm)・[native_obj_export.scm](../../../src/backends/common/native_obj_export.scm) のヘッダで `#ifdef PROTEUS_BUILD_DLL` → `__declspec(dllexport)` / `#else` → `__declspec(dllimport)`。
   - [160a_c_runtime_header.scm](../../../src/backends/c/160a_c_runtime_header.scm) の `.c` 側では `#ifdef PROTEUS_BUILD_DLL` 時のみ `__declspec(dllexport)` とし、静的 `--target=c-lib` コンパイル時の不要なエクスポートを回避。
3. **ビルド定義自動生成 (`--emit-build-files=cmake,pkgconfig`)**:
   - `Proteus<Mod>Config.cmake`（`${CMAKE_CURRENT_LIST_DIR}` ベースの再配置可能 `SHARED IMPORTED`、Linux `IMPORTED_SONAME` / Windows `IMPORTED_IMPLIB`）。
   - `<mod>.pc`（`prefix=${pcfiledir}` ベースの再配置可能 `pkg-config` 定義、Linux `Libs.private: -lm`）。
4. **検証結果**:
   - Full 3-stage `./bootstrap.sh`: `stage2-modular == stage3-modular` ビット完全一致（`bin/proteus-boot` `14,490,288 B`、SHA-256 `18151c8a4dfaf5708f65cafc9ca2dae5bea96d45464d4aa3da8ba86407f16263`）
   - `make -j4 jit cng vm` & `python3 scripts/verify_public_claims.py --sync`: PASS
   - `make wasm-codegen-preview`: `7,469,544 B`（`7.12 MiB < 7.50 MiB`）
   - `bash .githooks/pre-commit`: PASS（Zero Gauche、756 S-expr ファイル、202 `.sld` / 86 `.scm` R7RS トレーサビリティ、Wasm スタブ一致、17/17 module headers、130 Markdown ファイル 0 エラー）
   - `SKIP_STATIC_GATES=1 make test_fast`: PASS
   - `make test_shared_lib_packaging`: 6/6 PASS（Linux `.so` `SONAME` / `.map` / `nm -D` / `pkg-config`・Make 外部消費者実行、MinGW 実クロス PE32+ `.dll` + `.dll.a` + `.def` + `dllimport` `.exe` リンク、macOS `.dylib` mock argv / `@rpath` / CMake・`.pc`、`.dll` 拡張子推定、CWE-20/22/78 負例）
   - `make test_c_lib_ffi_e2e`: 6/6 PASS（Python `ctypes` / Go `cgo` / Rust `extern "C"` / `build/proteus-modular` パリティ）
   - `make test_native_obj_export_mode2`: PASS（x86-64 + AArch64 `qemu-aarch64`）
   - `make test_proteus_codegen_preview_wasm_e2e`: 7/7 PASS
   - `make test_verify_regression`: 73/73 PASS

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] Linux `.so`（`SONAME`・無名 `*.map` 可視性制御済み）、macOS `.dylib`（`-dynamiclib`・`@rpath` `install_name`）、Windows `.dll`（`PROTEUS_BUILD_DLL` `dllexport`/`dllimport`・`--out-implib`・`.def`）のリンク構成が正しく生成・検証されること
- [x] `--emit-build-files=cmake,pkgconfig` で出力された設定を用いて外部 CMake / Make プロジェクトから追加設定なしにリンク・実行できること（実環境では `cmake` 未導入のため `pkg-config`/Make 消費者実リンク実行＋CMake 設定構造検証、CI `cmake` 有効時は実 `find_package` 実行）
- [x] CWE-20 / CWE-22 / CWE-78 負例テストが Fail-Closed で 100% PASS すること
- [x] `make test_c_lib_ffi_e2e`、`bash tests/backend/test_shared_lib_packaging.sh`、`bash .githooks/pre-commit`、`./bootstrap.sh`（`stage2 == stage3`）、`SKIP_STATIC_GATES=1 make test_fast` がすべて PASS すること
