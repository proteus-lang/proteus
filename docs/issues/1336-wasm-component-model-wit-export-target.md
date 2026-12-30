---
ID: 1336
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Wasm Component Model (WIT) 輸出サポート（--target=wasm-component・export_abi.scm からの .wit 自動生成） (ID: 1336)

## 1. 概要 / Summary
現在、Proteus は Wasm32 コアモジュール輸出（`--target=wasm` / `--target=wasm-via-c` / `--target=wasm-js-via-c`）と C ABI 輸出（[export_abi.scm](../../src/backends/common/export_abi.scm)）を備えているが、Wasm エコシステムの標準相互運用規格である **Wasm Component Model（WIT: WebAssembly Interface Types）** にまだ対応していない。

本 Issue では、[export_abi.scm](../../src/backends/common/export_abi.scm) の型定義から `.wit` インターフェース定義および Canonical ABI アダプタを自動生成し、`--target=wasm-component` で単一コンポーネント `.wasm` を出力できるようにする。これにより、Wasmtime / Cloudflare Workers / Spin / Rust / Python / Go / JS から OS 別 `.so` ビルドや `ctypes`/`cgo` 手書きラッパなしで検証済み Proteus モジュールを安全に呼び出せるようになる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [export_abi.scm](../../src/backends/common/export_abi.scm)
  - [wasm_linker.scm](../../src/backends/common/wasm_linker.scm)
  - [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)
- 関連 Issue:
  - [Issue #1327 (export_abi.scm SSOT からの多言語型付きバインディング自動生成)](./closed/1000-1499/1327-export-abi-typed-bindings-generator-python-rust-go-cpp.md)
  - [Issue #1328 (Proof-Carrying ABI マニフェスト)](./closed/1000-1499/1328-proof-carrying-abi-attestation-manifest-export.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [export_abi.scm](../../src/backends/common/export_abi.scm)
- [ ] `src/backends/wasm/170f_wasm_wit_component.scm`（新規：`.wit` 生成＆ Canonical ABI ラッパ）
- [ ] [wasm_linker.scm](../../src/backends/common/wasm_linker.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] `tests/backend/test_wasm_component_wit.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1336-wasm-component-model-wit-export`

> （`polish-issue` フェーズで詳細化予定）

1. `(define-export ...)` の型体系（`i64` → `s64`, `f64` → `f64`, `bytes-slice` → `list<u8>`, `bytes-out` / `status-i32` → `result<list<u8>, s32>`）を WIT 構文へ写像するエミッタと、`cabi_realloc` を含む Canonical ABI ブリッジを実装する。
2. コア Wasm32 バイナリ（0-import サンドボックス検証済み）から Component Model バイナリをパッケージングする経路（内蔵コンポーネントエンコーダまたは `wasm-tools component new` 連携）を統合する。
3. Wasmtime または `jco` 等を用いた多言語ホスト呼出し E2E テストと、SAST Wasm インポート漏洩チェック（`SAST-WASM-001-IMPORT-LEAK`）の整合検証を追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `proteus export --target=wasm-component` で有効な `.wit` ファイルおよび Wasm Component バイナリが生成されること
- [ ] `examples/export/discount_rules.scm` を Wasm Component としてホストランタイムから呼び出し、`<lir-vm>` と結果が完全一致すること
- [ ] 意図しないホストインポート漏洩がないこと（`SAST-WASM-001-IMPORT-LEAK` 準拠）
- [ ] `make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
