---
ID: 1138
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] C ABI ライブラリ輸出工場（define-export・--target=c-lib / --target=shared・.h 自動生成・ホスト非干渉アリーナ）＆ Python/Go/Rust FFI テンプレート実装 (ID: 1138)

## 1. 概要 / Summary
Proteus で開発・検証した DSL や高速コア処理だけを既存システム（Python / Go / Rust 等）へ摩擦ゼロで組み込めるよう、C ABI ライブラリ輸出工場を構築する。[`src/backends/c/160_backend_c.scm`](../../src/backends/c/160_backend_c.scm) に `main()` 非生成・`static` 内部シンボル化のライブラリ出力モード（`--target=c-lib`）および `--target=shared`（`-fPIC -shared .so/.dylib`）を追加し、`(define-export ...)` 宣言からの型安全な C99 ヘッダ（`.h`）自動生成、ホスト非干渉の独立バンプアリーナ `proteus_ctx_t`、ならびに Python (`ctypes`) / Go (`cgo`) / Rust (`extern "C"`) の実証テンプレートを実装する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 §2 / §3 (C ABI 輸出契約・`--target=c-lib` / `--target=shared`)](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-13 (型付き機械語 LIR ＆ 多重バックエンド)](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-45 (ハードニング C99 パイプライン)](../designs/DSN-33-45-proteus_embedded_sast_dast_and_hardened_c99_architecture.md)
  - [REQ-01 (REQ-FR-03)](../requirements/REQ-01-system_requirements.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [160_backend_c.scm](../../src/backends/c/160_backend_c.scm)
- [ ] [driver.scm](../../src/driver/driver.scm), [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] `src/frontends/scheme/` (`define-export` 構文・境界ラッパ生成)
- [ ] `examples/export/python/`, `examples/export/go/`, `examples/export/rust/`（新設）
- [ ] `tests/backend/` ＆ `mk/` 関連 FFI E2E テスト

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1138-implement-c-abi-shared-library-export-and-ffi-templates`

1. （`polish-issue` にて `define-export` ABI 型変換仕様・`proteus_ctx_t` C 構造体設計・3言語 FFI テスト手順・DoD を確定する）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `--target=c-lib` が外部依存ゼロ・シンボル衝突ゼロの `.c` + `.h` を生成し、`--target=shared` で `.so` を出力できること。
- [ ] NULL 引数・バッファ容量不足・Fuel 超過等の境界異常値時に安全にエラーコード（`< 0`）を返しホストプロセスをクラッシュさせないこと。
- [ ] `examples/export/{python,go,rust}/` の FFI 往復テスト（マルチスレッド並列含む）が PASS すること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）を PASS すること。
