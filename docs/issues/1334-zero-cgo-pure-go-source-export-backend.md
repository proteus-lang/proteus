---
ID: 1334
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Zero-cgo Pure Go ソース輸出バックエンド（--target=go-lib: 高水準構造化出力・ゼロ依存ランタイム・go test オラクル同梱） (ID: 1334)

## 1. 概要 / Summary
Go 言語を採用するプロダクション現場では、`cgo` + `.so` 方式は「FFI 呼び出しオーバーヘッド」「静的シングルバイナリ化の阻害」「クロスコンパイル（`GOOS`/`GOARCH`）の複雑化」により敬遠されるケースが多い。

本 Issue では、Portable C（[160c_c_export.scm](../../src/backends/c/160c_c_export.scm)）および高水準 Scheme ライブラリ輸出（[180c_scheme_high.scm](../../src/backends/scheme/180c_scheme_high.scm), [180d_scheme_lib.scm](../../src/backends/scheme/180d_scheme_lib.scm)）の知見を横展開し、SAST / Axiom 検証・Direct Cogen 特化済みのルールエンジン・PEG パーサ・コーデックを**ゼロ `cgo`・標準ライブラリのみ依存の Pure Go パッケージ**（`<mod>.go` + `<mod>_test.go`）として納品できる `--target=go-lib` バックエンドを構築する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械 LIR・マルチターゲットバックエンドアーキテクチャ](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1308 (バックエンド出力 DCE Phase 1)](./closed/1000-1499/1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)
- 関連 Issue:
  - [Issue #1333 (Proof-Carrying Safe Rust ソース輸出バックエンド)](./closed/1000-1499/1333-proof-carrying-safe-rust-source-export-backend.md)
  - [Issue #1337 (Export 層クロスバックエンド差分オラクル)](./1337-export-layer-cross-backend-differential-oracle.md)
  - [Issue #1338 (Direct Cogen × 輸出工場 E2E ショーケース)](./1338-direct-cogen-export-factory-e2e-showcase-pipeline.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/backends/go/191_backend_go.scm`（新規：構造化 Pure Go エミッタ＆パッケージ生成）
- [ ] [export_abi.scm](../../src/backends/common/export_abi.scm)
- [ ] [135_lir_dce.scm](../../src/lir/135_lir_dce.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] `tests/backend/test_go_lib_export.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1334-zero-cgo-pure-go-source-export`

> （`polish-issue` フェーズで詳細化予定）

1. `(define-export ...)` の公開型（`i64` → `int64`, `f64` → `float64`, `bytes-slice` → `[]byte`, `bytes-out` → `([]byte, error)`, `status-i32` → `error`）およびコンテキスト構造体（`Context` + Fuel 上限・ローカルスライスプール）をイディオマティックな Go API へ写像する。
2. 構造化制御フロー（`for` / `if` / `switch`）と出力 DCE による最小ランタイムで `gofmt` 準拠のクリーンな Pure Go ソースを出力する（`import "C"` 一切不使用）。
3. `go test -race`、`go vet`、および `CGO_ENABLED=0 GOOS=linux/darwin/windows` クロスビルド通過と `<lir-vm>` 結果完全一致を検証する E2E テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `proteus export --target=go-lib` で `import "C"` を含まない Pure Go パッケージが生成され、`go vet`・`go test -race` を無修正で通過すること
- [ ] `CGO_ENABLED=0` のまま Linux / macOS / Windows 向けクロスビルドが成功すること
- [ ] 同一テストベクタに対して `<lir-vm>` および C 共有ライブラリと返り値・エラー・fuel 挙動が完全一致すること
- [ ] `make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
