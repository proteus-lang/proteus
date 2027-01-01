---
ID: 1337
種別: Feature
優先度: P1 (High)
カテゴリ: QA / Testing / Export
ステータス: Closed
完了日: 2027-01-01
---

# [FEAT/ENH] Export 層クロスバックエンド差分オラクル（<lir-vm> × .so × wasm × rust-lib × go-lib の ABI・ステータス・Fuel 完全一致検証） (ID: 1337)

## 1. 概要 / Summary
Proteus の `(define-export ...)` 輸出ターゲット（`shared` `.so`、`wasm`、`rust-lib`、`go-lib`）および参照実行（`bin/proteus-vm`）に対し、**同一フィクスチャ・同一正規化テストベクタ（27 ベクタ）で戻り値・ステータスコード・Fuel 枯渇挙動のビット完全一致を横断検証する 5-way 差分オラクル**を実装し、Makefile および CI（`.github/workflows/ci.yml` Job 4）へ常設化した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [export_oracle_suite.scm](../../../../tests/fixtures/export_oracle_suite.scm)
  - [test_export_diff_oracle.sh](../../../../tests/backend/test_export_diff_oracle.sh)
  - [test_compiler.mk](../../../../mk/test_compiler.mk)
  - [ci.yml](../../../../.github/workflows/ci.yml)
- 連携 Issue:
  - [Issue #1272 (Backend B0: LIR Opcode 準拠ゲート ＆ 差分検証基盤)](./1272-backend-b0-fix-test-c-remainder-and-add-lir-opcode-conformance-gate.md)
  - [Issue #1325 (Mode 2 共有ランタイム API ＆ ネイティブ --target=obj 輸出)](./1325-c-host-mode2-shared-runtime-api-and-native-obj-export.md)
  - [Issue #1327 (export_abi.scm SSOT からの多言語型付きバインディング自動生成)](./1327-export-abi-typed-bindings-generator-python-rust-go-cpp.md)
  - [Issue #1333 (Safe Rust ソース輸出)](./1333-proof-carrying-safe-rust-source-export-backend.md)
  - [Issue #1334 (Pure Go ソース輸出)](./1334-zero-cgo-pure-go-source-export-backend.md)
  - [Issue #1336 (Wasm Component Model / WIT 輸出)](../../1336-wasm-component-model-wit-export-target.md)

---

## 3. 実装内容 / Implementation Summary
- **Branch**: `feat/1337-export-layer-cross-backend-diff-oracle`（`src/` / `lib/` 変更ゼロ）
- **[export_oracle_suite.scm](../../../../tests/fixtures/export_oracle_suite.scm)**（新規）:
  - `eval-tier`（区分的ビジネスルール・負数・0）、`arith-boundary`（`0`, `-1`, `1`, `INT32_MAX`, `INT32_MIN`）、`fact-loop`（末尾再帰階乗 `0/1/10/12`）、`gcd-loop`（末尾再帰ユークリッド互除法）、`clamp3`（3 引数条件分岐）、`checksum-bytes`（空・ASCII・長めバイト列）、`echo-bytes`（正常 + `BUFFER_TOO_SMALL (-5)`）を `(define-export ...)` で公開
- **[test_export_diff_oracle.sh](../../../../tests/backend/test_export_diff_oracle.sh)**（新規・`build/tests/test_export_diff_oracle/` 完全隔離）:
  - 5 ターゲット実ツールチェーン検証：
    1. Reference (`bin/proteus-vm`)
    2. C Shared Library (`--target=shared` + `gcc -std=c99 -O2 -Wall -Wextra -Werror`)
    3. Wasm32 (`--target=wasm` + `node`, 0 imports 検証)
    4. Safe Rust (`--target=rust-lib` + `rustc --edition=2021 -D warnings`)
    5. Zero-cgo Pure Go (`--target=go-lib` + `CGO_ENABLED=0 go test`)
  - 正規化出力 `<fn>|<args>|<status>|<result>`（27 ベクタ）の全行厳密比較・乖離表出力
  - `PROTEUS_REQUIRE_EXPORT_ORACLE=1` Fail-Closed ツールチェーン検証
  - 負系自己検証（`800 -> 801` の 1 ベクタ意図的不一致注入で非ゼロ終了を確認）
- **[test_compiler.mk](../../../../mk/test_compiler.mk)** / **[ci.yml](../../../../.github/workflows/ci.yml)**:
  - `test_export_diff_oracle` ターゲット追加および CI Job 4 (`cross-backend-dce-and-export`) へ `PROTEUS_REQUIRE_EXPORT_ORACLE=1` で常設配線

---

## 4. オラクル初回実行で発見した実バックエンド課題（後続 Issue 候補）
本 Issue は `src/` 無変更（Option A）で完了とし、初回オラクル実行で実測検知した以下の 3 件を後続課題として記録する：
1. **`remainder` が `src/lir/129_lir_primitives.scm` に未実装**: スタンドアロン輸出（`--target=shared` 等）で `(remainder x y)` を使うと未宣言 `proteus_fn_remainder` で C コンパイル失敗する（`quotient` と `modulo` は実装済み）。
2. **`go-lib` (`src/backends/go/191_backend_go.scm:343`) の `modulo` セマンティクス差異**: `modulo` が `remainder` 同様の切捨て除算剰余 `proteusSafeRem` へ写像されており、負の被除数で R7RS `modulo` と乖離する。
3. **`go-lib` (`src/backends/go/191_backend_go.scm`) の `let` 初期化子内 `if` 未対応＆`err-box` 伝播漏れ**: `%go-lower-expr` が `if` を非対応とし `err-box` を立てた際、呼び出し元がエラーを返さず空スタブ Go コードを出力してしまう。

---

## 5. 検証結果 / Verification Results
- `PROTEUS_REQUIRE_EXPORT_ORACLE=1 make test_export_diff_oracle`: **PASS**
  - `[PASS] Reference generated 27 canonical vectors`
  - `[PASS] shared(.so): 27/27 vectors exact match`
  - `[PASS] wasm(node): 27/27 vectors exact match`
  - `[PASS] rust-lib: 27/27 vectors exact match`
  - `[PASS] go-lib: 27/27 vectors exact match`（`ok proteus/oracle 0.002s`）
  - `[PASS] Mutation self-check detected deliberate mismatch (800 != 801) and exited non-zero`
- `bash .githooks/pre-commit`: **PASS**（`lint_dockerfile` / `ci.yml` YAML + `timeout-minutes` 11/11、ゼロ Gauche、`lint_sexpr` 797 ファイル、`verify_module_headers`、R7RS トレーサビリティ、Public claims、Pages static、Markdown link audit 全 PASS）

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `PROTEUS_REQUIRE_EXPORT_ORACLE=1 make test_export_diff_oracle` が実ツールチェーン（Reference × `gcc` `.so` × `node` Wasm32 × `rustc` `rust-lib` × `go` `go-lib`）の 5 ターゲット全 27 ベクタで 100% 一致 PASS する
- [x] テストベクタが算術境界値（`0`, `-1`, `1`, `INT32_MAX`, `INT32_MIN`）・再帰／末尾呼出し・多引数／述語・`BUFFER_TOO_SMALL`・`FUEL_EXHAUSTED` をすべて網羅している
- [x] 負系自己検証（1 ベクタ意図的不一致注入）でオラクルが差分箇所を明示し非ゼロ終了することが確認されている
- [x] 全中間生成物が `build/tests/test_export_diff_oracle/` に隔離され、リポジトリルートやソースツリーを汚染しない
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) および [ci.yml](../../../../.github/workflows/ci.yml) に `test_export_diff_oracle` が配線され、`bash .githooks/pre-commit` と `make verify_md_links` がすべて PASS する
