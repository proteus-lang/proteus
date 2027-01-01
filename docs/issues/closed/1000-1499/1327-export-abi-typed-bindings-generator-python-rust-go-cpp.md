---
ID: 1327
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] `export_abi.scm` SSOT からの多言語型付きバインディング自動生成（`--emit-bindings=python,rust,go,cpp`） (ID: 1327)

## 1. 概要 / Summary

従来、[examples/export/README.md](../../../../examples/export/README.md) に用意されていた Python (`ctypes`) / Go (`cgo`) / Rust (`extern "C"`) 呼び出しコードは個別の手書きテンプレートであり、新しい `(define-export ...)` 関数や引数を追加するたびに各言語側の FFI 定義・型注釈・エラー処理・コンテキスト破棄コードを手動で同期する必要があった。

本 Issue では、[export_abi.scm](../../../../src/backends/common/export_abi.scm) に軽量正規化 IR とエラーコード表を追加し、新規 [export_bindings.scm](../../../../src/backends/common/export_bindings.scm)（`BACKEND_MULTI_TOOLS_PASSES` 専用・Wasm プレビュー `+0 B`）により `proteus export --emit-bindings=python,rust,go,cpp` から 4 言語の**型付き・メモリ安全なボイラープレートゼロのバインディングパッケージ**を決定論的に自動生成する機能を実装した。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1138 (C ABI 共有ライブラリ輸出 ＆ FFI テンプレート)](./1138-implement-c-abi-shared-library-export-and-ffi-templates.md)
  - [examples/export/discount_rules.scm](../../../../examples/export/discount_rules.scm)
- 関連 Issue:
  - [Issue #1326 (クロス OS 共有ライブラリ実運用化 ＆ CMake/pkg-config 自動出力)](./1326-cross-os-shared-library-dylib-dll-and-cmake-pkgconfig-export.md)
  - [Issue #1337 (Export 層クロスバックエンド差分オラクル)](./1337-export-layer-cross-backend-differential-oracle.md)

---

## 3. セキュリティ・境界・不変条件 / Security & Invariants

1. **CWE-20 / CWE-94（識別子サニタイズ＆コードインジェクション防止）**: `--emit-bindings=` CSV の許可リスト検証、生 `--module-name`・関数名・引数名の `export-abi-valid-raw-ident?` による早期 Fail-Closed 拒否（サニタイズ前検証）、および Python / Rust / Go / C++20 全 4 言語の予約語衝突エスケープ・引数重複回避を実装した。
2. **CWE-22（パストラバーサル防止）**: `--bindings-dir=<dir>` および生成する全ファイルパス・親ディレクトリを `%driver-safe-export-path?`（`diagnostic-safe-output-path?` + `batch-safe-path?` + 引用符拒否）で検証する。
3. **CWE-125 / CWE-400 / ゼロ長スライス安全化**: Python/Rust/Go/C++20 すべてで空スライス時の `NULL`/`nil` 安全ガード、`bytes-out` の `-5`（`PROTEUS_ERR_BUFFER_TOO_SMALL`）自動拡張リトライ上限（16 回 / 16 MiB）、および `ContextManager` / `Drop` / `Close()` / move-only RAII による確実な解放を強制した。
4. **Wasm 予算保護（`+0 B`）**: 新規 [export_bindings.scm](../../../../src/backends/common/export_bindings.scm) は [sources.mk](../../../../mk/sources.mk) の `BACKEND_MULTI_TOOLS_PASSES` のみに登録し、`build/proteus-codegen-preview.wasm` は `7,469,544 B`（`7.12 MiB < 7.50 MiB`・`+0 B`）を維持。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [export_abi.scm](../../../../src/backends/common/export_abi.scm)（`export-abi-error-codes`, `export-abi-valid-raw-ident?`, `export-abi-normalize-ident`, `export-abi-normalize-spec`）
- [x] [export_bindings.scm](../../../../src/backends/common/export_bindings.scm)（新規：Python / Rust / Go / C++20 決定論的生成器）
- [x] [sources.mk](../../../../mk/sources.mk)（`BACKEND_MULTI_TOOLS_PASSES` に `export_bindings.scm` 追加）
- [x] [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm)（`export_bindings.scm` include）
- [x] [module_header.scm](../../../../src/core/module_header.scm)（新規ヘルパ 5 シンボル export）
- [x] [driver.scm](../../../../src/driver/driver.scm)（`--emit-bindings=`, `--bindings-dir=`, 早期 CWE-94 検証, 再帰 mkdir, ファイル生成配線）
- [x] [examples/export/README.md](../../../../examples/export/README.md)（自動生成フロー案内）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile) / [ci.yml](../../../../.github/workflows/ci.yml)（`test_export_bindings_e2e` 登録・CI 接続）
- [x] [test_export_bindings_e2e.sh](../../../../tests/backend/test_export_bindings_e2e.sh)（新規 6 グループ E2E）

---

## 5. 実装内容と検証結果 / Implementation & Verification

Target Branch: `feat/1327-export-abi-typed-bindings-generator`

1. **`export_abi.scm` 正規化 IR**: `i32`/`i64`/`u64`/`f64`/`bool`/`status-i32`/`bytes-slice`/`bytes-out`・エラーコード表（`0`, `-1`..`-5`）・生識別子検証（`export-abi-valid-raw-ident?`）を SSOT として追加。
2. **4 言語生成器（タイムスタンプ非依存・決定論的）**:
   - **Python**: `python/<mod>.py`（`ctypes` `argtypes`/`restype`、`ContextManager` `with`、冪等 `close()`、`ProteusError` 派生例外、`-5` 倍増リトライ）、`python/<mod>.pyi`、`python/pyproject.toml`。
   - **Rust**: `rust/<mod>-sys/`（`extern "C"` 生宣言）＋ `rust/<mod>/`（`Drop`・`Send`・`Result<T, ProteusError>`・`&[u8]`/`Vec<u8>`・`bytes-out` 未使用時は `MAX_OUT_*` 非出力で 0 warning）。
   - **Go**: `go/go.mod` ＋ `go/<mod>.go`（`cgo`、`Close()`、空スライス `nil` ガード、`unsafe` 条件付き import、`WithCap` リトライ）。
   - **C++20**: `cpp/<mod>.hpp`（ヘッダオンリー move-only RAII `Context`、`std::span<const std::uint8_t>`、`std::vector<std::uint8_t>`、自己完結かつ C++20 キーワードエスケープ済み `extern "C"` 宣言）。
3. **検証結果**:
   - Full 3-stage `./bootstrap.sh`: `stage2-modular == stage3-modular` ビット完全一致（`bin/proteus-boot` `14,630,400 B`、SHA-256 `9156894b5689298abf8ee7e023776ecbbcbc49a5335fa49933571d0586893e1b`）
   - `make -j4 jit cng vm` & `python3 scripts/verify_public_claims.py --sync`: PASS
   - `make wasm-codegen-preview`: `7,469,544 B`（`7.12 MiB < 7.50 MiB`・**`+0 B`**）
   - `bash .githooks/pre-commit`: PASS（Zero Gauche、757 S-expr ファイル、202 `.sld` / 86 `.scm` R7RS トレーサビリティ、Wasm スタブ一致、17/17 module headers、129 Markdown ファイル 0 エラー）
   - `SKIP_STATIC_GATES=1 make test_fast`: PASS（`check_scheme_no_diff`: 0 diff）
   - `make test_export_bindings_e2e`: 6/6 PASS（実 Python 3 / `rustc --edition 2021` 0 warning / Go `cgo` / `g++ -std=c++20 -O2 -Wall -Wextra -Werror`、空スライス、`-5` リトライ、fuel 枯渇・リセット、8 スレッド並列、予約語衝突、バイト完全決定性、CWE-20/22/94 負例）
   - `make test_shared_lib_packaging`: 6/6 PASS
   - `make test_c_lib_ffi_e2e`: 6/6 PASS
   - `make test_native_obj_export_mode2`: PASS
   - `make test_proteus_codegen_preview_wasm_e2e`: 7/7 PASS
   - `make test_verify_regression`: 73/73 PASS

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] `--emit-bindings=python,rust,go,cpp` が手書き修正なしで Python / Rust / Go / C++ 各ツールチェーンの構文・型チェックおよび実行テストに PASS すること
- [x] コンテキスト生成〜解放、`bytes-out` リサイズリトライ（上限付き）、fuel 枯渇エラー変換、マルチスレッド独立実行が全対象言語で検証されること
- [x] CWE-20 / CWE-22 / CWE-94（予約語衝突・インジェクション・トラバーサル）負例テストが Fail-Closed で PASS すること
- [x] `proteus-codegen-preview.wasm` への影響が `+0 B`（`< 7.50 MiB`）であり、`bash .githooks/pre-commit`、`./bootstrap.sh`（`stage2 == stage3`）、`SKIP_STATIC_GATES=1 make test_fast` がすべて PASS すること
