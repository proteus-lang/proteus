---
ID: 1326
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] クロス OS 共有ライブラリ実運用化（macOS .dylib / Windows .dll 生成修正）＆ CMake / pkg-config ビルド定義自動出力 (ID: 1326)

## 1. 概要 / Summary
現行の共有ライブラリ生成パス（[driver.scm](../../src/driver/driver.scm)）には、クロス OS 実運用上の以下の課題が存在する。

1. **OS 依存共有ライブラリフラグの未分岐**: 拡張子 `.dylib` を `'shared` ターゲットと推定する実装がある一方、実際のリンク呼び出しは `-fPIC -shared -fvisibility=hidden -O2 -std=c99 -o <out> <c> -lm` を固定発行しており、macOS での `-dynamiclib -install_name @rpath/<name>.dylib` や、Windows (MinGW/Clang) での `.dll`＋インポートライブラリ（`--out-implib` / `.def`）・`-lm` 除外に対応していない。
2. **シンボルバージョニングおよび既存ビルドシステム統合の欠如**: Linux `.so` の `-Wl,-soname,...` / バージョンスクリプト、および既存 C/C++ プロジェクトへ数行で組み込むための `Proteus<Mod>Config.cmake`・`<mod>.pc`（`pkg-config`）自動出力機能が未整備である。

本 Issue では `.so` / `.dylib` / `.dll` の各 OS 標準規約に準拠した共有ライブラリ出力と、CMake / `pkg-config` ビルドファイル自動生成を実装し、既存システムへの導入障壁を最小化する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1138 (C ABI 共有ライブラリ輸出 ＆ FFI テンプレート)](./closed/1000-1499/1138-implement-c-abi-shared-library-export-and-ffi-templates.md)
  - [examples/export/README.md](../../examples/export/README.md)
- 関連 Issue:
  - [Issue #1325 (Mode 2 共有ランタイム API ＆ ネイティブ --target=obj 輸出)](./1325-c-host-mode2-shared-runtime-api-and-native-obj-export.md)
  - [Issue #1327 (export_abi.scm SSOT からの多言語型付きバインディング自動生成)](./1327-export-abi-typed-bindings-generator-python-rust-go-cpp.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [export_abi.scm](../../src/backends/common/export_abi.scm)
- [ ] [160a_c_runtime_header.scm](../../src/backends/c/160a_c_runtime_header.scm)
- [ ] [160c_c_export.scm](../../src/backends/c/160c_c_export.scm)
- [ ] [examples/export/README.md](../../examples/export/README.md)
- [ ] [ci.yml](../../.github/workflows/ci.yml)
- [ ] `tests/backend/test_shared_lib_packaging.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1326-cross-os-shared-lib-and-cmake-pkgconfig`

> （`polish-issue` フェーズで詳細化予定）

1. 出力拡張子および `--target-os=linux|macos|windows`（未指定時はホスト／出力拡張子から安全推定）に基づき、共有ライブラリリンクコマンドを OS 別に正しく構築する（Linux: `-fPIC -shared -Wl,-soname,...` + バージョンスクリプト、macOS: `-dynamiclib -install_name @rpath/...`、Windows: `-shared -Wl,--out-implib,...` + `.def`・`-fPIC`/`-lm` 除外）。
2. `--emit-build-files=cmake,pkgconfig` オプションを追加し、CWE-22 安全パス検証付きで `Proteus<Mod>Config.cmake` および `<mod>.pc` を同時生成する。
3. 生成された CMake / `pkg-config` 定義を使ってダミーの C/C++ ホストプロジェクトをビルド・リンク・実行する E2E テストと、macOS/Windows フラグ構築のユニット・クロスコンパイル検証を追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] Linux `.so`（`SONAME` / 可視性制御済み）、macOS `.dylib`（`-dynamiclib` / `@rpath` `install_name`）、Windows `.dll`（`__declspec(dllexport)` + import lib）それぞれのリンク構成が正しく生成・検証されること
- [ ] `--emit-build-files=cmake,pkgconfig` で出力された設定を用いて外部 CMake / Make プロジェクトから追加設定なしにリンク・実行できること
- [ ] パストラバーサル・コマンドインジェクション（CWE-22 / CWE-78）負例テストが Fail-Closed で PASS すること
- [ ] `make test_c_lib_ffi_e2e`、`make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
