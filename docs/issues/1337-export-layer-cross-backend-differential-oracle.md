---
ID: 1337
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Export 層クロスバックエンド差分オラクル（<lir-vm> × .so × wasm × ソース輸出の ABI・ステータス・Fuel 完全一致検証） (ID: 1337)

## 1. 概要 / Summary
Proteus のコアコンパイラ本体には 5 系統バックエンド差分オラクル（[Issue #1272](./closed/1000-1499/1272-backend-b0-fix-test-c-remainder-and-add-lir-opcode-conformance-gate.md) 等）が存在するが、**`(define-export ...)` 境界を経由した外部 ABI 出力群**（`--target=c-lib` / `shared` / `obj` / `wasm-via-c` / `wasm` / 将来の `rust-lib`・`go-lib`・`wasm-component`）を同一テストベクタで横断比較する差分オラクルがまだ存在しない。

マーシャリング境界（負数・`INT64_MIN`/`INT64_MAX`・NaN/±0.0・空スライス・出力バッファ不足 `BUFFER_TOO_SMALL`・Fuel 枯渇・例外トラップ・マルチスレッド同時実行）の微妙な挙動乖離を CI で自動捕捉するため、Export 層専用のクロスバックエンド差分検証ハーネスを構築する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1272 (Backend B0: LIR Opcode 準拠ゲート ＆ 差分検証基盤)](./closed/1000-1499/1272-backend-b0-fix-test-c-remainder-and-add-lir-opcode-conformance-gate.md)
  - [examples/export/discount_rules.scm](../../examples/export/discount_rules.scm)
- 連携 Issue:
  - [Issue #1325 (Mode 2 共有ランタイム API ＆ ネイティブ --target=obj 輸出)](./closed/1000-1499/1325-c-host-mode2-shared-runtime-api-and-native-obj-export.md)
  - [Issue #1327 (export_abi.scm SSOT からの多言語型付きバインディング自動生成)](./closed/1000-1499/1327-export-abi-typed-bindings-generator-python-rust-go-cpp.md)
  - [Issue #1333 (Safe Rust ソース輸出)](./closed/1000-1499/1333-proof-carrying-safe-rust-source-export-backend.md)
  - [Issue #1334 (Pure Go ソース輸出)](./closed/1000-1499/1334-zero-cgo-pure-go-source-export-backend.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `tests/backend/test_export_diff_oracle.sh`（新規：Export 層クロスバックエンド差分ハーネス）
- [ ] `tests/fixtures/export_oracle_suite.scm`（新規：境界値・エラー・Fuel・スライス網羅テストモジュール）
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [ci.yml](../../.github/workflows/ci.yml)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1337-export-layer-cross-backend-diff-oracle`

> （`polish-issue` フェーズで詳細化予定）

1. 全エクスポート型（`i64`, `f64`, `bytes-slice`, `bytes-out`, `status-i32`）の正常系・境界値・エラー系（バッファ不足・ゼロ除算・Fuel 枯渇・例外捕捉）を網羅する共通フィクスチャと JSON テストベクタを整備する。
2. 同一入力に対し、`<lir-vm>` 参照実行・`--target=shared`（C ABI `.so`）・`--target=wasm-via-c`（Node/WASI）・`--target=obj`（および導入後に `rust-lib` / `go-lib` / `wasm-component`）を並列実行し、返り値・出力バイト列・ステータスコード・エラー隔離のビット完全一致を自動比較する。
3. `make test_export_diff_oracle` を定義して CI へ常設化する（`build/tests/$@/` 隔離対応）。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `make test_export_diff_oracle` で `<lir-vm>` × `.so` × `wasm`（＋利用可能ターゲット）の全テストベクタが 100% 一致 PASS すること
- [ ] 意図的な境界値・ステータス不一致注入時にオラクルが差分箇所を明示して FAIL すること（自己検証）
- [ ] 並列ビルド隔離（`#1314` 規約）および CI 実行時間予算内で安定動作すること
- [ ] `make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
