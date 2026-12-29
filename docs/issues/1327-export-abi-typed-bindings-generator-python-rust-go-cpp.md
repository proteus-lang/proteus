---
ID: 1327
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] export_abi.scm SSOT からの多言語型付きバインディング自動生成（--emit-bindings=python,rust,go,cpp） (ID: 1327)

## 1. 概要 / Summary
現在、[examples/export/](../../examples/export/README.md) に用意されている Python (`ctypes`) / Go (`cgo`) / Rust (`extern "C"`) 呼び出しコードは個別の手書きテンプレートであり、ユーザーが新しい `(define-export ...)` 関数や引数を追加するたびに各言語側の FFI 定義・型注釈・エラー処理・コンテキスト破棄コードを手動で同期する必要がある。

本 Issue では、[export_abi.scm](../../src/backends/common/export_abi.scm) が保持するエクスポート仕様（関数名・引数/戻り値型 `i64` / `f64` / `bytes-slice` / `bytes-out` / `status-i32` 等）を単一情報源（SSOT）とし、`proteus export --emit-bindings=python,rust,go,cpp` により主要 4 言語の**型付き・メモリ安全なボイラープレートゼロのバインディングパッケージ**を自動生成する機能を実装する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1138 (C ABI 共有ライブラリ輸出 ＆ FFI テンプレート)](./closed/1000-1499/1138-implement-c-abi-shared-library-export-and-ffi-templates.md)
  - [examples/export/discount_rules.scm](../../examples/export/discount_rules.scm)
- 関連 Issue:
  - [Issue #1326 (クロス OS 共有ライブラリ実運用化 ＆ CMake/pkg-config 自動出力)](./1326-cross-os-shared-library-dylib-dll-and-cmake-pkgconfig-export.md)
  - [Issue #1337 (Export 層クロスバックエンド差分オラクル)](./1337-export-layer-cross-backend-differential-oracle.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [export_abi.scm](../../src/backends/common/export_abi.scm)
- [ ] `src/backends/common/export_bindings.scm`（新規：Python / Rust / Go / C++20 バインディング生成器）
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [examples/export/README.md](../../examples/export/README.md)
- [ ] `tests/backend/test_export_bindings_e2e.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1327-export-abi-typed-bindings-generator`

> （`polish-issue` フェーズで詳細化予定）

1. [export_abi.scm](../../src/backends/common/export_abi.scm) の型メタデータ（スカラー・スライス・出力バッファ・エラーコード・フラット構造体）を正規化し、全バインディング生成器が共有する IR を定義する。
2. `src/backends/common/export_bindings.scm` を新設し、以下の 4 ターゲットを出力する。
   - **Python**: 型付き `ctypes` ラッパ（`ContextManager` 対応）＋ `.pyi` スタブ ＋ `pyproject.toml`
   - **Rust**: `*-sys` `extern "C"` 定義 ＋ `Drop` 実装済み安全 RAII ラッパ（`Result<..., ProteusError>`）
   - **Go**: `cgo` パッケージ（`Close()` / `bytes` スライス安全ピン留め・`status-i32` → `error` 変換）
   - **C++20**: ヘッダオンリー RAII ラッパ（`std::span<const uint8_t>` + 独自デリータ付きハンドル）
3. `discount_rules.scm` から自動生成した各言語バインディングを実コンパイル・実実行（マルチスレッド呼び出し含む）して検証する E2E テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `--emit-bindings=python,rust,go,cpp` で生成されたコードが、手書き修正なしで Python / Rust / Go / C++ 各ツールチェーンの構文・型チェックおよび実行テストに PASS すること
- [ ] コンテキスト生成〜解放および `bytes-out` バッファ不足リトライ／fuel 枯渇エラー変換が全言語で正しく機能すること
- [ ] 識別子サニタイズ（予約語衝突・インジェクション防止：CWE-20 / CWE-94）および出力パス検証（CWE-22）が負例テスト込みで PASS すること
- [ ] `make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
