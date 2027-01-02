---
ID: 1366
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] Direct Cogen 生成 <dsl>c のマルチバックエンド輸出工場標準装備（--target=shared|wasm|scheme-lib|c-lib ＆ examples/dsl/ 実用 DSL 横展開） (ID: 1366)

## 1. 概要 / Summary
現行の Direct Cogen が生成するスタンドアロン `<dsl>c` CLI（[cogen.scm](../../../../src/workbench/cogen.scm) `synthesize-compiler-cli-source`）には、調査の結果以下の具体的ギャップが確認された:

1. **マルチバックエンド輸出未対応**: `<dsl>c` は `--target=elf|c|scheme|eval` の 4 種のみで、`export_abi.scm` / `180d_scheme_lib.scm` / `driver.scm` がすでに提供する輸出工場ターゲット（`--target=shared` [`.so`/`.dylib`]・`--target=c-lib`・`--target=wasm`・`--target=wasm-via-c`・`--target=scheme-lib` [R7RS `.sld`]）および `--dce-output`・`--module-name`・`--scheme-lib-name` を起動する経路と、入力フィールドを `(define-export (eval-rule (f0 i64) ...) -> i64 ...)` として出力する残余エミッタを持たない。
2. **括弧始まり中置式の判別不足**: 現行の `%cg-parse-guest` / `%cg-stream-parse-and-specialize` は先頭文字が `(` であれば無条件に S 式扱いするため、`examples/dsl/mini_rules/sample.rules` のような括弧で始まる中置ルール（`(status >= 500 && latency > 200) ? 2 : ...`）を `<dsl>c` が直接パースできない。また `--stream-cps` 経路（`%cg-st-and` / `%cg-st-or`）は `AND` / `OR` キーワードに未対応である。
3. **実用 DSL サンプルの不足**: `examples/dsl/` は `mini_rules` の 1 種のみで、セキュリティイベント判定等の別ドメイン DSL（`cti_ql`）が未配置である。

本 Issue では上記を解消し、ユーザーが独自 DSL から単一の `<dsl>c` コマンドで Python (`ctypes`)・C99・Node/ブラウザ Wasm・他 R7RS 処理系へ即座に持ち出せるワークフローを確立する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-22 言語ワークベンチ・インタプリタ生成アーキテクチャ](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [cogen.scm](../../../../src/workbench/cogen.scm)
  - [cti_ql.scm](../../../../src/workbench/examples/cti_ql.scm)
  - [test_mini_rules_e2e.sh](../../../../tests/workbench/test_mini_rules_e2e.sh)
  - [test_c_lib_ffi_e2e.sh](../../../../tests/backend/test_c_lib_ffi_e2e.sh)
  - [Issue #1135 (30min Verified DSL Tutorial & Unified CLI Entry)](1135-add-30min-verified-dsl-tutorial-and-unified-cli-entry.md)
  - [examples/dsl/mini_rules/README.md](../../../../examples/dsl/mini_rules/README.md)
- 連携 Issue:
  - [Issue #1326 (クロス OS 共有ライブラリ実運用化 ＆ CMake/pkg-config 自動出力)](1326-cross-os-shared-library-dylib-dll-and-cmake-pkgconfig-export.md)
  - [Issue #1327 (export_abi.scm SSOT からの多言語型付きバインディング自動生成)](1327-export-abi-typed-bindings-generator-python-rust-go-cpp.md)
  - [Issue #1338 (「Direct Cogen × 輸出工場」E2E ショーケースパイプライン)](1338-direct-cogen-export-factory-e2e-showcase-pipeline.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [cogen.scm](../../../../src/workbench/cogen.scm)（`synthesize-compiler-cli-source` 拡張）
- [x] [examples/dsl/mini_rules/README.md](../../../../examples/dsl/mini_rules/README.md)
- [x] [cti_ql.peg](../../../../examples/dsl/cti_ql/cti_ql.peg)（新規）
- [x] [cti_ql_interp.scm](../../../../examples/dsl/cti_ql/cti_ql_interp.scm)（新規）
- [x] [sample.ctiql](../../../../examples/dsl/cti_ql/sample.ctiql)（新規）
- [x] [README.md](../../../../examples/dsl/cti_ql/README.md)（新規）
- [x] [test_cogen_dslc_multi_target_export.scm](../../../../tests/workbench/test_cogen_dslc_multi_target_export.scm)（新規）
- [x] [test_cogen_dslc_multi_target_export.sh](../../../../tests/workbench/test_cogen_dslc_multi_target_export.sh)（新規）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [Makefile](../../../../Makefile)

> 注記: `export_abi.scm`・`180d_scheme_lib.scm`・`driver.scm` はすでに全 5 輸出ターゲット（`shared` / `c-lib` / `wasm` / `wasm-via-c` / `scheme-lib`）および `--dce-output` を実装済みのため、ギャップが顕在化しない限り無変更で再利用する。

---

## 4. セキュリティ・脅威モデルと設計制約 / Security & Constraints
- **CWE-20（CLI 引数バリデーション）**:
  - `--target=<tgt>` は `{elf, c, scheme, eval, shared, c-lib, wasm, wasm-via-c, scheme-lib}` の厳格許可リストで検証し、未知ターゲットは `COGEN-INVALID-TARGET`（終了コード `1`）で Fail-Closed 拒否する。
  - `--module-name`・`--scheme-lib-name` の不正識別子・欠損値は `COGEN-INVALID-ARG`（終了コード `1`）で Fail-Closed 拒否する。
- **CWE-78（コマンドインジェクション防止）**:
  - `<dsl>c` から Proteus コンパイラ（`%cg-find-proteus-compiler`）への委譲はシェルを介さない `process-exec`（argv リスト渡し）のみを使用する。
- **CWE-22（パストラバーサル防止）**:
  - 入力・出力・一時ファイルパスはすべて `%cg-valid-path?` で検証する。
- **CWE-400（リソース枯渇防止）**:
  - 既存のパーサ・特化深度上限 `*cogen-cli-max-depth* = 500` に加え、`define-export` 出力時の引数数上限 `64` を強制する。
- **Wasm Preview サイズ予算 ＆ ゼロ差分**:
  - `proteus-codegen-preview.wasm < 7.5 MiB`（現状 `7,656,324 B` / `7.30 MiB`、余裕 `203.1 KiB`）を維持し、`check_scheme_no_diff`（0 diff）を厳守する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1366-cogen-dslc-multi-backend-export`

1. **`synthesize-compiler-cli-source` 拡張（[cogen.scm](../../../../src/workbench/cogen.scm)）**:
   - **括弧始まり中置式判別 `%cg-looks-like-sexpr?`**: 先頭が `(` の場合でも、直後が演算子／既知 S 式フォーム（`let` / `if` / `begin` / `+` / `-` / `*` / `/` 等）でなければ中置パーサへ通すようにし、`examples/dsl/mini_rules/sample.rules` や `examples/dsl/cti_ql/sample.ctiql` を `--stream-cps` / `--no-stream-cps` 双方で正しくパースする。また `%cg-st-and` / `%cg-st-or` で `AND` / `OR` キーワードを受け付ける。
   - **輸出用残余コード生成器 `%cg-emit-export-scheme-program`**: `lir` と出現順フィールドリスト `(car slots-box)`（上限 `64`）から、`(define-export (eval-rule (f0 i64) ...) -> i64 <body-with-params>)` を出力する（`LIR-SLOT-REF` を直接型付き `i64` パラメータシンボルへ置換）。
   - **マルチターゲット CLI 解析 ＆ `process-exec` 委譲**:
     - `--target=shared|c-lib|wasm|wasm-via-c|scheme-lib`（既存 `elf|c|scheme|eval` 維持）、`--dce-output`、`--module-name <name>` / `--module-name=<name>`、`--scheme-lib-name <name>` / `--scheme-lib-name=<name>` を追加。
     - 未知 `--target=` は `COGEN-INVALID-TARGET`、不正識別子／欠損引数は `COGEN-INVALID-ARG`（終了コード `1`）で Fail-Closed 拒否。
     - 輸出ターゲット指定時は、解決済み Proteus コンパイラ（`%cg-find-proteus-compiler`: `./bin/proteus` / `./build/proteus-modular` / `./bin/proteus-boot` を優先）へ `process-exec` で `--target=<tgt>`・`--module-name`（または `--scheme-lib-name`）・任意の `--dce-output`・`-o <out>`・一時 `.scm` を渡し、`guard` で一時ファイルを確実に削除する。

2. **[examples/dsl/mini_rules/README.md](../../../../examples/dsl/mini_rules/README.md) 更新**:
   - `<dsl>c` 単体からの `--target=shared`（Python `ctypes`）・`--target=c-lib`・`--target=wasm` / `wasm-via-c`（Node.js）・`--target=scheme-lib`（R7RS `.sld`）・`--dce-output` 手順を相対リンクのみで追記する。

3. **新規実用 DSL サンプル `examples/dsl/cti_ql/` 追加**:
   - `cti_ql.peg`、`cti_ql_interp.scm`（`(proteus workbench)` ステージ多相評価器、`0=BENIGN` / `1=SUSPICIOUS` / `2=CRITICAL`、`lint_sexpr` 準拠）、`sample.ctiql`、`README.md` を追加する。

4. **単体・E2E 検証スイート（`tests/workbench/test_cogen_dslc_multi_target_export.{scm,sh}`、[test_compiler.mk](../../../../mk/test_compiler.mk)、[Makefile](../../../../Makefile)）**:
   - `.scm`: `synthesize-compiler-cli-source` が生成するコードに新ターゲット・`%cg-emit-export-scheme-program`・`%cg-looks-like-sexpr?`・CWE-20 エラーコード（`COGEN-INVALID-TARGET` / `COGEN-INVALID-ARG`）が含まれることを検証。
   - `.sh`: `bin/proteus-cogen` で `mini_rulesc` と `cti_qlc` を生成し、以下を全入力ベクタで `Now` インタプリタ・ELF と 100% 一致検証する:
     - `--target=shared`（Python 3 `ctypes`）
     - `--target=c-lib`（GCC テストハーネス）
     - `--target=wasm` および `--target=wasm-via-c`（Node.js `WebAssembly.instantiate`）
     - `--target=scheme-lib`（`bin/proteus-vm` および `gosh -r7`）
     - `--dce-output` 併用動作、および不正 `--target=` / `--module-name` の CWE-20 Fail-Closed 拒否（終了コード `1`）
   - `test_cogen_dslc_multi_target_export` を [test_compiler.mk](../../../../mk/test_compiler.mk)・`LINT_SEXPR_CMD`（`examples/dsl/cti_ql/cti_ql_interp.scm` 含む）・[Makefile](../../../../Makefile) `.PHONY` に登録する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] Direct Cogen で生成した `<dsl>c` 単体（`mini_rulesc`・`cti_qlc`）から `--target=shared` / `c-lib` / `wasm` / `wasm-via-c` / `scheme-lib`（および `--dce-output`）がすべて出力でき、外部ホスト（Python `ctypes` / GCC / Node Wasm / `proteus-vm`・`gosh -r7`）から実行できること
- [x] すべてのターゲット出力が `Now` 評価および ELF 実行と全テストベクタで 100% 結果一致すること
- [x] CWE-20（`COGEN-INVALID-TARGET` / `COGEN-INVALID-ARG`）・CWE-22・CWE-78（ゼロシェル `process-exec`）・CWE-400（深度 `500`・引数数 `64`）ガードが機能すること
- [x] `examples/dsl/mini_rules/` および `examples/dsl/cti_ql/` のドキュメント・相対リンク・E2E テストがすべて PASS すること
- [x] `proteus-codegen-preview.wasm < 7.5 MiB` が維持されること
- [x] 以下の全品質ゲートが PASS すること:
  - `make test_cogen_dslc_multi_target_export`、`make test_mini_rules_e2e`、`make test_workbench_cogen`、`make test_proteus_codegen_preview_wasm_e2e`
  - `make lint_sexpr`、`make verify_module_headers`、`make verify_zero_gauche`、`make verify_md_links`
  - `./bootstrap.sh`（`stage2 == stage3`）、`make -j4 jit cng vm`
  - `bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、`make test_verify_regression`

---

## 7. 検証サマリー / Verification Summary
- **3-Stage Bootstrap (`stage2 == stage3`)**: SHA-256 `584114dee21934a047cf69244bd51daaffb44ca38d2fd9d1b997662210c5804e`（`bin/proteus-boot`: `16,193,952 B`、全 18 モジュール + `proteus_kernel_stdlib (.s/.o)` + 最終 ELF ビット完全一致）
- **Wasm Preview Size Budget**: `proteus-codegen-preview.wasm = 7,656,324 B`（`7.30 MiB < 7.5 MiB`、増分 `0 B`、余裕 `+207,996 B / 203.1 KiB`、`test_proteus_codegen_preview_wasm_e2e` 全 8 グループ PASS）
- **テスト結果**:
  - `make test_cogen_dslc_multi_target_export`: 18/18 単体 ＋ 5/5 E2E（`mini_rulesc` / `cti_qlc` → `elf` / `shared` [Python `ctypes`] / `c-lib` [GCC] / `wasm`・`wasm-via-c` [`4,238 B`, 0 imports, Node.js] / `scheme-lib` [`proteus-vm`・`gosh -r7`] 全ベクタ一致、`AND`/`OR` キーワード両モード一致、CWE-20/22 負例 5 件拒否、README 相対リンク健全性）PASS
  - `make test_mini_rules_e2e`: 6/6 PASS
  - `make test_workbench_cogen` / `make test_cogen_psds_bta_and_tiers`: PASS
  - `make test_r7rs_traceability`: 203 `.sld` / 86 `.scm` 100% PASS
  - `make sync_public_claims && make verify_public_claims`: PASS
  - `SKIP_STATIC_GATES=1 make test_fast`: PASS（`check_scheme_no_diff`: 0 diff）
  - `make test_verify_regression`: 73/73 PASS
  - `make -j4 lint_sexpr verify_module_headers verify_zero_gauche verify_md_links`: PASS（822 ファイル / 107 md ファイル、0 エラー）
