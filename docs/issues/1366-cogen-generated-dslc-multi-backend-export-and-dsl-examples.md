---
ID: 1366
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Direct Cogen 生成 <dsl>c のマルチバックエンド輸出工場標準装備（--target=shared|wasm|scheme-lib|c-lib ＆ examples/dsl/ 実用 DSL 横展開） (ID: 1366)

## 1. 概要 / Summary
現行の Direct Cogen が生成するスタンドアロン `<dsl>c` CLI（[cogen.scm](../../src/workbench/cogen.scm) `synthesize-compiler-cli-source`）は、主にスタンドアロン ELF 実行バイナリまたは C ソース出力に限定されており、また [examples/dsl/](../../examples/dsl/mini_rules/README.md) にある実例も `mini_rules` の 1 種のみである。

本 Issue では、Direct Cogen が生成するすべての `<dsl>c` に対して **Proteus 輸出工場のマルチバックエンド出口（`--target=shared` [.so/.dylib]・`--target=c-lib`・`--target=wasm` / `wasm-via-c`・`--target=scheme-lib` [R7RS `.sld`]）** を標準装備させ、さらに `examples/dsl/` に実用 DSL サンプル群（例：セキュリティフィルタ／クエリ DSL・価格計算ルール DSL）を横展開する。これにより、ユーザーが独自 DSL を書いた直後に Python (`ctypes`)・Go・Rust・ブラウザ Playground・他 R7RS 処理系へ即座に持ち出せるワークフローを確立する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-22 言語ワークベンチ・インタプリタ生成アーキテクチャ](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [Issue #1135 (30min Verified DSL Tutorial & Unified CLI Entry)](./closed/1000-1499/1135-add-30min-verified-dsl-tutorial-and-unified-cli-entry.md)
  - [examples/dsl/mini_rules/README.md](../../examples/dsl/mini_rules/README.md)
- 連携 Issue:
  - [Issue #1326 (クロス OS 共有ライブラリ実運用化 ＆ CMake/pkg-config 自動出力)](./closed/1000-1499/1326-cross-os-shared-library-dylib-dll-and-cmake-pkgconfig-export.md)
  - [Issue #1327 (export_abi.scm SSOT からの多言語型付きバインディング自動生成)](./closed/1000-1499/1327-export-abi-typed-bindings-generator-python-rust-go-cpp.md)
  - [Issue #1338 (「Direct Cogen × 輸出工場」E2E ショーケースパイプライン)](./closed/1000-1499/1338-direct-cogen-export-factory-e2e-showcase-pipeline.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [cogen.scm](../../src/workbench/cogen.scm)
- [ ] [export_abi.scm](../../src/backends/common/export_abi.scm)
- [ ] [180d_scheme_lib.scm](../../src/backends/scheme/180d_scheme_lib.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [examples/dsl/mini_rules/README.md](../../examples/dsl/mini_rules/README.md)
- [ ] `examples/dsl/cti_ql/`（新規：セキュリティ検知・フィルタ DSL サンプル）
- [ ] `tests/workbench/test_cogen_dslc_multi_target_export.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1366-cogen-dslc-multi-backend-export`

> （`polish-issue` フェーズで詳細化予定）

1. `cogen.scm` の残余コード出力器が自動的に `(define-export ...)` シグネチャ（ゲスト DSL の入力フィールド・戻り値型から導出）を付与できるようにし、生成 `<dsl>c` に `--target=elf|c-lib|shared|wasm|wasm-via-c|scheme-lib` および `--dce-output` を標準実装する。
2. `examples/dsl/mini_rules/` から `<dsl>c --target=shared`（Python `ctypes` 呼出し）・`--target=wasm-via-c`（Node/ブラウザ実行）・`--target=scheme-lib`（R7RS `.sld` ロード）をすべて実行可能にする。
3. 新規実用 DSL サンプル（例：`examples/dsl/cti_ql/` — ログ／イベント検知ルール DSL）を追加し、単一 DSL ソースから全ターゲットで結果完全一致する E2E テストを整備する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] Direct Cogen で生成した `<dsl>c` 単体から `--target=shared` / `c-lib` / `wasm-via-c` / `scheme-lib` がすべて出力でき、外部ホスト（Python `ctypes` / Node Wasm / R7RS インタプリタ）から実行できること
- [ ] すべてのターゲット出力が `Now` 評価および ELF 実行と 100% 結果一致すること
- [ ] `examples/dsl/mini_rules/` および新規 DSL サンプルのドキュメント・相対リンク・E2E テストがすべて PASS すること
- [ ] `make test_workbench_cogen`、`make verify_md_links`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
