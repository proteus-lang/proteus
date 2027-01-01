---
ID: 1334
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] Zero-cgo Pure Go ソース輸出バックエンド（--target=go-lib: 高水準構造化出力・ゼロ依存ランタイム・go test オラクル同梱） (ID: 1334)

## 1. 概要 / Summary
SAST / Axiom 検証済みの `(define-export ...)` モジュールを、**ゼロ `cgo`・標準ライブラリのみ依存の Pure Go パッケージ**（`go.mod` + `<pkg>.go` + `<pkg>_test.go`）として決定論的に出力する `--target=go-lib` バックエンド（[src/backends/go/191_backend_go.scm](../../../../src/backends/go/191_backend_go.scm)）を実装した。

## 2. 設計・実装 / Design, ABI Mapping & Security
- **パッケージ構成**:
  - `go.mod`: `module proteus/<pkg>` / `go 1.22`
  - `<pkg>.go`: `DefaultFuel`, `MaxSliceLen` (16 MiB), `ErrFuelExhausted`, `ErrInvalidInput`, `ErrBufferTooSmall`, `Context`, `NewContext()`, `NewContextWithFuel()`, `tickFuel()`, `proteusSafeDiv`, `proteusSafeRem`、およびエクスポート関数群（PascalCase 変換）
  - `<pkg>_test.go`: 自動生成の `TestGeneratedSmokeAndFuel`（正常呼出＋Fuel 枯渇検証）および `TestGeneratedConcurrentRace`（8-goroutine `-race` 並行テスト）
- **ABI 型写像**: `i64 -> int64`, `i32 -> int32`, `u64 -> uint64`, `f64 -> float64`, `bool -> bool`, `bytes-slice -> []byte`, `bytes-out -> ([]byte, error)`, `status-i32 -> error`
- **セキュリティ & 決定論性**:
  - `--module-name`（Go 識別子・予約語拒否、CWE-20 / CWE-94）および `-o`（`..` パストラバーサル拒否、CWE-22）
  - 未対応オペコード・未定義変数は `GO-EXPORT-001` で Fail-Closed 拒否
  - `gofmt -l` クリーン（0 件）、ゼロ `import "C"` / `#cgo`、同一入力に対してバイト完全一致出力

## 3. 実測・検証結果
- **`tests/backend/test_go_lib_export.sh`**（`go version go1.22.2 linux/amd64` 実機検証）: **6/6 グループ PASS**
  - 2 回独立エクスポートのバイト完全一致（`go.mod`, `discount.go`, `discount_test.go`）: **PASS**
  - ゼロ `import "C"` / `#cgo` & `gofmt -l` クリーン: **PASS**
  - `go vet ./...` & `go test -v -race ./...`（`TestGeneratedSmokeAndFuel`, `TestGeneratedConcurrentRace`, `TestOracleParity`）: **PASS**
  - `CGO_ENABLED=0` クロスビルド（`linux/amd64`, `darwin/arm64`, `windows/amd64`）: **ALL PASS**
  - CWE-22 / CWE-20 / CWE-94 および `GO-EXPORT-001`（`make-vector`）Fail-Closed 拒否: **PASS**
- **3 段階 `./bootstrap.sh`**: **PASS**（全 18 モジュール + `stage2-modular == stage3-modular` ビット完全一致、SHA-256: `fbbd7ae4509a1089b2e38c45b40593e48b2a32a500b7771a8170ed5ec1613627`）
- **`make -j4 jit cng vm`**: **PASS**
- **`make test_verify_regression`**: **73/73 PASS**
- **`SKIP_STATIC_GATES=1 make test_fast`**: **PASS**
- **`bash .githooks/pre-commit`**: **PASS**

## 4. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械 LIR・マルチターゲットバックエンドアーキテクチャ](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1308 (バックエンド出力 DCE Phase 1)](1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)
  - [Issue #1333 (Proof-Carrying Safe Rust ソース輸出バックエンド)](1333-proof-carrying-safe-rust-source-export-backend.md)
  - [Issue #1337 (Export 層クロスバックエンド差分オラクル)](../../1337-export-layer-cross-backend-differential-oracle.md)
  - [Issue #1338 (Direct Cogen × 輸出工場 E2E ショーケース)](../../1338-direct-cogen-export-factory-e2e-showcase-pipeline.md)

## 5. 変更ファイル / Changed Files
- [x] [src/backends/go/191_backend_go.scm](../../../../src/backends/go/191_backend_go.scm)（新規）
- [x] [mk/sources.mk](../../../../mk/sources.mk)
- [x] [scripts/build_manifest.sexp](../../../../scripts/build_manifest.sexp)
- [x] [src/core/module_header.scm](../../../../src/core/module_header.scm)
- [x] [src/driver/driver.scm](../../../../src/driver/driver.scm)
- [x] [tests/backend/test_go_lib_export.sh](../../../../tests/backend/test_go_lib_export.sh)（新規）
- [x] `bin/proteus-boot` および公開ハッシュ同期ファイル（`README.md`, `SECURITY.md`, `benchmarks/VERIFIED_MANIFEST.md`, `site/index.html`）

## 6. 完了条件 / Success Criteria (DoD)
- [x] `proteus export --target=go-lib` で `import "C"` を含まない Pure Go パッケージが決定論生成され、`gofmt -l`・`go vet`・`go test -race` を無修正で通過する。
- [x] `CGO_ENABLED=0` で `linux/amd64`・`darwin/arm64`・`windows/amd64` 向けクロスビルドが成功する。
- [x] 同一テストベクタに対して期待値・エラー・fuel 挙動が完全一致し、CWE-22 / CWE-20 / CWE-94 および `GO-EXPORT-001` 負テストが Fail-Closed 拒否される。
- [x] `make verify_zero_gauche`、`make lint_sexpr`、3 段階 `./bootstrap.sh`、`make -j4 jit cng vm`、`pre-commit`、`test_fast`、`test_verify_regression` がすべて PASS する。
