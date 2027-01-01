---
ID: 1337
種別: Feature
優先度: P1 (High)
カテゴリ: QA / Testing / Export
ステータス: Open (In Progress)
---

# [FEAT/ENH] Export 層クロスバックエンド差分オラクル（<lir-vm> × .so × wasm × rust-lib × go-lib の ABI・ステータス・Fuel 完全一致検証） (ID: 1337)

## 1. 概要 / Summary
Proteus はすでに複数の `(define-export ...)` 輸出ターゲット（`shared` `.so`、`wasm` / `wasm-via-c`、`rust-lib`、`go-lib`、さらに [Issue #1336](./closed/1000-1499/1336-wasm-component-model-wit-export-target.md) の `wasm-component`）を備え、各ターゲットには個別の単体テストが存在する。しかし、**同一のモジュール・同一の入力ベクタに対して全エクスポートターゲットがビット完全一致の戻り値・エラーコード・Fuel 枯渇挙動を返すこと**を横断検証する統一差分オラクルがまだ存在しない。

また、現在の検証ホストには `gcc`、`node`、`rustc`/`cargo`、`go` がすべて導入済みであるため、モックではなく実ツールチェーンを用いた **5-way Export 層クロスバックエンド差分オラクル** をそのまま構築・常設化できる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [examples/export/discount_rules.scm](../../examples/export/discount_rules.scm)
  - [test_compiler.mk](../../mk/test_compiler.mk)
  - [ci.yml](../../.github/workflows/ci.yml)
- 連携 Issue:
  - [Issue #1272 (Backend B0: LIR Opcode 準拠ゲート ＆ 差分検証基盤)](./closed/1000-1499/1272-backend-b0-fix-test-c-remainder-and-add-lir-opcode-conformance-gate.md)
  - [Issue #1325 (Mode 2 共有ランタイム API ＆ ネイティブ --target=obj 輸出)](./closed/1000-1499/1325-c-host-mode2-shared-runtime-api-and-native-obj-export.md)
  - [Issue #1327 (export_abi.scm SSOT からの多言語型付きバインディング自動生成)](./closed/1000-1499/1327-export-abi-typed-bindings-generator-python-rust-go-cpp.md)
  - [Issue #1333 (Safe Rust ソース輸出)](./closed/1000-1499/1333-proof-carrying-safe-rust-source-export-backend.md)
  - [Issue #1334 (Pure Go ソース輸出)](./closed/1000-1499/1334-zero-cgo-pure-go-source-export-backend.md)
  - [Issue #1336 (Wasm Component Model / WIT 輸出)](./closed/1000-1499/1336-wasm-component-model-wit-export-target.md)

---

## 3. 技術設計 / Technical Design

### 3.1 共通フィクスチャ (`tests/fixtures/export_oracle_suite.scm`)
純粋 R7RS + `(define-export ...)` で構成され、以下のカテゴリを網羅する共通テストモジュールを作成する：
1. **整数算術・オーバーフロー境界値**:
   - `0`, `-1`, `1`, `INT32_MAX` (`2147483647`), `INT32_MIN` (`-2147483648`), 53-bit 安全境界、および `INT64_MAX` / `INT64_MIN`（対応ターゲットでの飽和／ラップ／エラー挙動を含む境界ケース）
2. **分岐・再帰・末尾呼出しループ**:
   - 階乗（`factorial`）、フィボナッチ（`fibonacci`）、最大公約数（`gcd`）、区分的ビジネスルール計算（割引・ティア判定等）
3. **多引数・真偽値／述語関数**:
   - 複数引数（`i64` / `bool` 等）の組合せと境界条件判定
4. **Fuel 枯渇・エラーコード境界**:
   - 同一計算に対する十分 Fuel（正常完了 `OK`）と不足 Fuel（`FUEL_EXHAUSTED` エラーコード返却）の双方

テストベクタは決定論的な正規化テーブル（`tests/fixtures/export_oracle_vectors.txt` またはハーネス内蔵カノニカルテーブル）で単一ソース管理する。

### 3.2 5-Way 差分オラクルランナー (`tests/backend/test_export_diff_oracle.sh`)
- 並列ビルド隔離（`#1314` 規約）に従い、作業ディレクトリを `build/tests/test_export_diff_oracle/` に完全隔離する（リポジトリルート汚染ゼロ）。
- 同一テストベクタを以下の **5 ターゲット** で実行する：
  1. **Reference**: `bin/proteus-vm`（または `bin/proteus-boot` ネイティブ実行）による参照評価
  2. **C Shared Library (`.so`)**: `--target=shared` で生成＋`gcc` C99 ドライバハーネス
  3. **Wasm32 (Node.js)**: `--target=wasm`（または `wasm-via-c`）で生成＋`node` WebAssembly 実行ハーネス
  4. **Pure Rust (`rust-lib`)**: `--target=rust-lib` で生成＋`cargo test` / `rustc` ドライバハーネス
  5. **Pure Go (`go-lib`)**: `--target=go-lib` で生成＋`go test`（`CGO_ENABLED=0`）ドライバハーネス
- **正規化出力プロトコル**:
  - 全ターゲットの出力を `<fn>|<args>|<status>|<result>` 形式の 1 行 1 ベクタ正規化テキストへ統一する。
  - Reference に対して残り 4 バックエンドを全行厳密 `diff` 比較し、1 件でも乖離があれば対象バックエンド・関数名・入力引数・期待値・実測値を表形式で明示出力して即 FAIL する。
- **ツールチェーン要件と Fail-Closed モード**:
  - ホスト環境には `gcc` / `node` / `rustc` / `cargo` / `go` がすべて導入済み。
  - `PROTEUS_REQUIRE_EXPORT_ORACLE=1`（CI 既定）時は必要ツールチェーン欠損も FAIL（Fail-Closed）扱いとし、サイレントスキップを防止する。

### 3.3 負系自己検証（オラクル変異テスト / Mutation Self-Check）
- ハーネス末尾で、一時コピーしたバックエンド出力の 1 ベクタ（結果値またはステータスコード）に意図的な不一致を注入する。
- 比較関数がその不一致を正確に検知し、非ゼロ終了すること（偽 PASS しないこと）を自動検証する。

### 3.4 ビルド・CI 統合
- [test_compiler.mk](../../mk/test_compiler.mk) に `test_export_diff_oracle` ターゲットを追加する。
- [ci.yml](../../.github/workflows/ci.yml) の Job 4（エクスポート系レーン `cross-backend-dce-and-export`）に `PROTEUS_REQUIRE_EXPORT_ORACLE=1 make test_export_diff_oracle` を常設配線する。

### 3.5 セキュリティ・堅牢性要件
- 生成ハーネス・一時ディレクトリはすべて `build/tests/test_export_diff_oracle/` 配下とし、終了時クリーンアップ（またはデバッグ時保持）と安全な引用符エスケープを徹底する（CWE-22 / CWE-78）。
- 各ターゲット実行には妥当なタイムアウトを設け、Fuel テストが無限ループしてもハングしないようにする。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `tests/fixtures/export_oracle_suite.scm`（新規：算術・境界値・再帰・末尾呼出し・多引数・述語・Fuel 共通フィクスチャ）
- [ ] `tests/fixtures/export_oracle_vectors.txt`（任意・新規：カノニカル入力ベクタを外部ファイル分離する場合）
- [ ] `tests/backend/test_export_diff_oracle.sh`（新規：5-way 実行・正規化差分比較・変異自己検証ハーネス）
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)（`test_export_diff_oracle` ターゲット追加）
- [ ] [ci.yml](../../.github/workflows/ci.yml)（Job 4 export レーンへの `PROTEUS_REQUIRE_EXPORT_ORACLE=1` 配線）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1337-export-layer-cross-backend-diff-oracle`

### Batch A: 共通フィクスチャ＆テストベクタ作成
- `tests/fixtures/export_oracle_suite.scm` を新規作成し、以下を `(define-export ...)` で公開する：
  - 整数算術・境界値関数（`0`, `-1`, `1`, `INT32_MAX`, `INT32_MIN`, 53-bit/`INT64` 境界）
  - 分岐・再帰・末尾呼出し関数（`factorial`, `fibonacci`, `gcd`, 区分的ルール）
  - 多引数・述語関数
  - Fuel 境界確認関数（正常完了ケース＋`FUEL_EXHAUSTED` ケース）
- 決定論的テストベクタ（内蔵テーブルまたは `tests/fixtures/export_oracle_vectors.txt`）を定義し、`<fn>|<args>|<status>|<result>` 正規化仕様を固定する。

### Batch B: 5-Way 差分オラクル＆変異自己検証ハーネス実装
- `tests/backend/test_export_diff_oracle.sh` を新規作成する（`build/tests/test_export_diff_oracle/` 完全隔離・`set -euo pipefail`・`pipefail` SIGPIPE 回避規約準拠）。
  1. ツールチェーン検出（`gcc`, `node`, `rustc`/`cargo`, `go`, `bin/proteus-vm` / `bin/proteus-boot`）と `PROTEUS_REQUIRE_EXPORT_ORACLE=1` 時の Fail-Closed 拒否を実装。
  2. Reference / `shared (.so)` / `wasm`（Node.js）/ `rust-lib`（`cargo test` or `rustc`）/ `go-lib`（`CGO_ENABLED=0 go test`）の 5 ターゲットを生成・実行し、正規化出力 `<fn>|<args>|<status>|<result>` を採取。
  3. Reference に対する 4 バックエンド全件差分比較を実装（乖離時は見やすいベクタ差分テーブルを表示して FAIL）。
  4. 一時コピー出力に 1 ベクタ不一致を注入し、比較関数が確実に検知して非ゼロ終了する負系自己検証を実装。

### Batch C: Makefile / CI 配線＆品質ゲート検証
- [test_compiler.mk](../../mk/test_compiler.mk) に `test_export_diff_oracle` を追加する。
- [ci.yml](../../.github/workflows/ci.yml) の export レーンへ `PROTEUS_REQUIRE_EXPORT_ORACLE=1 make test_export_diff_oracle` を配線する。
- `make test_export_diff_oracle`、`bash .githooks/pre-commit`、`make verify_md_links`（および `src/` 無変更のため再ブートストラップ不要を確認）を通し、Issue を更新・クローズする。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] `PROTEUS_REQUIRE_EXPORT_ORACLE=1 make test_export_diff_oracle` が実ツールチェーン（Reference × `gcc` `.so` × `node` Wasm32 × `rustc`/`cargo` `rust-lib` × `go` `go-lib`）の 5 ターゲット全ベクタで 100% 一致 PASS する
- [ ] テストベクタが算術境界値（`0`, `-1`, `1`, `INT32_MAX`, `INT32_MIN`, 64-bit 境界）・再帰／末尾呼出し・多引数／述語・`FUEL_EXHAUSTED` をすべて網羅している
- [ ] 負系自己検証（1 ベクタ意図的不一致注入）でオラクルが差分箇所を明示し非ゼロ終了することが確認されている
- [ ] 全中間生成物が `build/tests/test_export_diff_oracle/` に隔離され、リポジトリルートやソースツリーを汚染しない
- [ ] [test_compiler.mk](../../mk/test_compiler.mk) および [ci.yml](../../.github/workflows/ci.yml) に `test_export_diff_oracle` が配線され、`bash .githooks/pre-commit`（`verify_zero_gauche`・`lint_sexpr`・`lint_dockerfile` 含む）と `make verify_md_links` がすべて PASS する
