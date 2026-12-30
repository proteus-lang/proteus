---
ID: 1333
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] Proof-Carrying Safe Rust ソース輸出バックエンド（--target=rust-lib: O3 Uniqueness / Axiom :borrow 写像による #![forbid(unsafe_code)]・no_std クレート生成） (ID: 1333)

## 1. 概要 / Summary（現状監査結果）
既存の C 輸出（[160c_c_export.scm](../../../../src/backends/c/160c_c_export.scm)）や一般的な C→Rust トランスパイラ（`c2rust` 等）は低水準ポインタ操作を含むため、生成コードが `unsafe` ブロックだらけになり、受け入れ先 Rust チームのレビュー・保守・`no_std` 組込み導入の妨げになる。

実コード監査の結果、本バックエンドは既存の以下の SSOT 基盤を再利用して構築できることが確認された：

1. **Export ABI SSOT**: `extract-define-export-forms`（[stdlib_shaker.scm](../../../../src/core/stdlib_shaker.scm)）および `export-abi-normalize-spec`（[export_abi.scm](../../../../src/backends/common/export_abi.scm)）が `(define-export ...)` の正規型（`i64`, `i32`, `u64`, `f64`, `bool`, `bytes-slice`, `bytes-out`, `status-i32`）と 6 種の標準エラーコード（`0`..`-5`）を既に単一正本として管理している。
2. **Rust 規約・検証証明書基盤**: [export_bindings.scm](../../../../src/backends/common/export_bindings.scm) が Rust キーワードエスケープ（`%eb-escape-rust`）および `ProteusError` 命名規約を確立済みであり、[export_attestation.scm](../../../../src/backends/common/export_attestation.scm) が決定論的 SHA-256 + SAST/PCO `.proteus-attestation.json` 生成を提供している。
3. **Phase O3 静的一意性・領域解析**: [120c_uniqueness_region.scm](../../../../src/frontends/scheme/120c_uniqueness_region.scm) が `L_lifted`（`100_contify` 後、名前付き `let` ループは構造化 `%cont-fun` ノード）上で `analyze-uniqueness-program`、`analyze-regions-program`、および `uniqueness-export-fbip-contracts` を提供している。
4. **Axiom 型付き LIR 借用契約**: [typed_lir.scm](../../../../src/axiom/typed_lir.scm) が `axiom-lookup-lir-contract`、`lir-contract-borrows`（`:borrow` `ro`/`rw`）、`lir-contract-reg-types`、および `lir-contract-decreases`（`AXIOM-MEETS-001` / `002` / `003`）を提供している。
5. **出力 DCE 基盤**: [135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm) および [backend_driver.scm](../../../../src/backends/common/backend_driver.scm) が到達可能性 DCE と `ProgramFacts` を提供しており、高水準ソース輸出の参考実装として [180c_scheme_high.scm](../../../../src/backends/scheme/180c_scheme_high.scm) / [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm) が存在する。
6. **ホストツールチェーン監査**: 本環境では `rustc 1.75.0`（`/usr/bin/rustc`）および `cargo`（`/usr/bin/cargo`）が利用可能だが、`cargo clippy` は未導入である。したがって `rustc --crate-type=lib --edition=2021 -D warnings`・`RUSTFLAGS="-D warnings" cargo check --lib`・`cargo test` を必須ゲートとし、`cargo clippy --all-targets -- -D warnings` は導入環境で条件付き実行する。
7. **Wasm 予算保護**: 新設する [190_backend_rust.scm](../../../../src/backends/rust/190_backend_rust.scm) は [sources.mk](../../../../mk/sources.mk) の `BACKEND_MULTI_TOOLS_PASSES` のみに追加し、`WASM_CODEGEN_PREVIEW_SRCS` / `WASM_COMPILER_SRCS` から除外することで Playground Wasm 予算への影響を **`+0 B`** に抑える。

本 Issue ではこれらを統合し、SAST / Axiom 検証済みロジックを **`#![forbid(unsafe_code)]` かつ `#![no_std]` 準拠のクリーンな Rust クレート**（`Cargo.toml`・`src/lib.rs`・Axiom/O3 証明コメント・ユニットテストハーネス同梱）として出力できる `--target=rust-lib` バックエンドを構築する。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-13 型付き機械 LIR・マルチターゲットバックエンドアーキテクチャ](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
- 関連ソース / サンプル:
  - [190_backend_rust.scm](../../../../src/backends/rust/190_backend_rust.scm)
  - [export_abi.scm](../../../../src/backends/common/export_abi.scm)
  - [export_bindings.scm](../../../../src/backends/common/export_bindings.scm)
  - [export_attestation.scm](../../../../src/backends/common/export_attestation.scm)
  - [160c_c_export.scm](../../../../src/backends/c/160c_c_export.scm)
  - [180c_scheme_high.scm](../../../../src/backends/scheme/180c_scheme_high.scm)
  - [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm)
  - [120c_uniqueness_region.scm](../../../../src/frontends/scheme/120c_uniqueness_region.scm)
  - [typed_lir.scm](../../../../src/axiom/typed_lir.scm)
  - [135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)
  - [stdlib_shaker.scm](../../../../src/core/stdlib_shaker.scm)
  - [driver.scm](../../../../src/driver/driver.scm)
  - [sources.mk](../../../../mk/sources.mk)
  - [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm)
  - [module_header.scm](../../../../src/core/module_header.scm)
  - [discount_rules.scm](../../../../examples/export/discount_rules.scm)
  - [test_rust_lib_export.sh](../../../../tests/backend/test_rust_lib_export.sh)
- 関連 Issue:
  - [Issue #1299 (Phase O3: 静的一意性解析・FBIP・リージョン推論)](./1299-opt-o3-static-uniqueness-fbip-and-region-inference.md)
  - [Issue #1308 (バックエンド出力 DCE Phase 1)](./1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)
  - [Issue #1334 (Zero-cgo Pure Go ソース輸出バックエンド)](../../1334-zero-cgo-pure-go-source-export-backend.md)
  - [Issue #1337 (Export 層クロスバックエンド差分オラクル)](../../1337-export-layer-cross-backend-differential-oracle.md)

---

## 3. 脅威モデル ＆ セキュリティ不変条件 / Threat Model & Security Invariants

| 脅威 / CWE | リスク | 対策 / 不変条件 |
| :--- | :--- | :--- |
| **CWE-20** (入力・識別子検証不備) | 不正な `--module-name` や `define-export` 署名、Rust 予約語衝突により壊れた/意図しないクレートが出力される | `export-abi-valid-raw-ident?` による厳密識別子検証、型タグ許可リスト検証、および `%eb-escape-rust` による Rust 予約語エスケープを必須化 |
| **CWE-22 / CWE-78** (パストラバーサル / コマンドインジェクション) | `-o <crate-dir>` に `..` やシェルメタ文字が含まれ、想定外ディレクトリへファイル作成・上書きされる | `%driver-safe-export-path?` で出力クレートパスと補助パス（`Cargo.toml` / `src/lib.rs` / `.proteus-attestation.json`）を厳密検証し、ディレクトリ作成はシェル非経由の `sys-mkdir` のみ使用 |
| **CWE-94 / CWE-119 / CWE-787** (`unsafe` 混入 / コード注入 / メモリ安全破壊) | 非安全な構文やコメント脱出により生成 Rust コードへ任意コード・`unsafe` が混入する | ・生成 `src/lib.rs` 冒頭に **`#![forbid(unsafe_code)]`** および **`#![no_std]`** を無条件強制（`unsafe` トークン出現時はコンパイル不能）<br>・`///` 証明コメント・識別子内の制御文字/`\r`/`\n` をサニタイズ<br>・`call/cc`, `dynamic-wind`, `%inline-asm`, 生メモリ操作, エスケープクロージャ, FFI/syscall 検出時は **Fail-Closed (`RUST-EXPORT-001`)** で即拒否 |
| **CWE-125 / CWE-190** (境界外アクセス / 整数オーバーフロー・ゼロ除算) | スライス範囲外・過大入力・ゼロ除算・`i64::MIN / -1` によるパニックまたは UB | ・`PROTEUS_MAX_SLICE_LEN = 16 * 1024 * 1024` 検証（超過時は `Err(ProteusError::Bounds)`）<br>・`.get()` 安全スライス参照（範囲外は `Err(ProteusError::Bounds)`）<br>・算術演算は `wrapping_*` ＋ 明示的ゼロ除算 / `i64::MIN / -1` ガード（`Err(ProteusError::InvalidArg)`）<br>・`bytes-out` で `out.len() < src.len()` 時は `Err(ProteusError::BufferTooSmall)` |
| **CWE-400** (無限ループ / リソース枯渇) | 再帰・`%cont-fun` ループの非停止により呼び出し元がハングする | `ProteusContext::tick_fuel()` を関数入口および `%cont-fun` ループバックエッジに挿入し、`fuel_limit > 0` 到達時は `Err(ProteusError::FuelExhausted)` を返却 |
| **CWE-807** (偽装証明 / 未検証アテステーション) | `--self-sast` や Axiom 契約検証が失敗しているのに証明書付きクレートが出荷される | `--emit-attestation` は `--self-sast` 有効・違反 `0`・`proof-forged-seal-count == 0` を Fail-Closed 条件とし、生成 `src/lib.rs` の SHA-256 をマニフェストへ記録 |
| **既存 Scheme 回帰ゼロ / Wasm 予算保護** | `check_scheme_no_diff` 差分発生または Playground Wasm 肥大化 | ・既存 Scheme コード生成経路へ非干渉（`make check_scheme_no_diff` **0 diff lines**）<br>・`190_backend_rust.scm` を `WASM_CODEGEN_PREVIEW_SRCS` / `WASM_COMPILER_SRCS` から除外（`+0 B`） |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [190_backend_rust.scm](../../../../src/backends/rust/190_backend_rust.scm)（新規：構造化 Safe Rust IR 解析・O3 Uniqueness / Axiom `:borrow` 写像・export-root DCE・`#![forbid(unsafe_code)]` / `#![no_std]` `Cargo.toml` + `src/lib.rs` + ユニットテストハーネスエミッタ）
- [x] [driver.scm](../../../../src/driver/driver.scm)（`--target=rust-lib` CLI 解析、`extract-define-export-forms`、Axiom `define-lir-contract` 登録、`sys-mkdir` ＋ `%driver-write-text-file` によるクレート出力、`--dce-output`・`--emit-attestation` 接続）
- [x] [sources.mk](../../../../mk/sources.mk) & [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm)（`BACKEND_RUST_PASSES` を `BACKEND_MULTI_TOOLS_PASSES` のみへ登録）
- [x] [module_header.scm](../../../../src/core/module_header.scm)（`rust-lib-validate-specs!`・`emit-rust-lib-crate-files`・`axiom-valid-lir-contract?`・`axiom-register-lir-contract!` を公開）
- [x] [test_rust_lib_export.sh](../../../../tests/backend/test_rust_lib_export.sh)（新規：E2E 差分検証・`#![no_std]` / `cargo test`・DCE・セキュリティ負例・アテステーション往復スイート）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（`test_rust_lib_export` ターゲット登録）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1333-proof-carrying-safe-rust-export`

### Phase 1: Rust ターゲット規約 ＆ 型・ABI マッピング
1. 共通ランタイムヘッダ（`src/lib.rs` 冒頭）を設計する：
   - `#![forbid(unsafe_code)]` および `#![no_std]`（ユニットテストモジュールのみ `#[cfg(test)]`）
   - `PROTEUS_MAX_SLICE_LEN: usize = 16 * 1024 * 1024`
   - `ProteusError` 列挙型（`export-abi-error-codes` SSOT と 1:1 対応：`InvalidArg = -1`, `Bounds = -2`, `FuelExhausted = -3`, `ArenaOom = -4`, `BufferTooSmall = -5`）
   - `ProteusContext`（`fuel_limit: u64`, `fuel_used: u64`, `last_error: Option<ProteusError>`, `reset()`, `tick_fuel()`）
2. `(define-export ...)` 型写像を固定する：
   - `i64` → `i64`, `i32` → `i32`, `u64` → `u64`, `f64` → `f64`, `bool` → `bool`
   - `bytes-slice` → `&[u8]`, `bytes-out` → `&mut [u8]`（戻り値 `Result<usize, ProteusError>`）
   - `status-i32` → `Result<i32, ProteusError>`（`bytes-out` 併用時は書き込みバイト長 `Result<usize, ProteusError>`）
   - 決定論的 `Cargo.toml`（`edition = "2021"`, ゼロ外部依存）を生成する。

### Phase 2: `L_lifted` 構造化 Safe Rust 降格 ＆ Export-Root DCE (`src/backends/rust/190_backend_rust.scm`)
1. `L_lifted` プログラム（`(%program (fn ...) main-expr)`）から、`define-export` 関数群をルートとする到達可能性 DFS/ワークリスト（export-root DCE）を実行し、未到達の内部関数および未使用ランタイムヘルパを除去する。
2. 以下の安全な構造化構文をクリーンな Rust へ降格する：
   - 制御フロー: `if`, `let`, `let*`, `cond`, `begin`, `%cont-fun` 末尾再帰ループ（Rust `loop { ... continue; break ...; }`）
   - 演算: `+`, `-`, `*`（`wrapping_*`）, `quotient`, `remainder`, `modulo`（ゼロ除算 / `i64::MIN / -1` ガード付き）, 比較・論理・ビット演算
   - バイト列: `bytevector-length`, `bytevector-u8-ref`（`.get()` → `Bounds`）, `bytevector-u8-set!`（`.get_mut()` → `Bounds`）, `bytes-out` 返却コピー（`BufferTooSmall` チェック付き）
   - ローカルスカラ・固定長配列（領域解析で非エスケープ確定したもの）
3. 未サポート／非安全構文（`call/cc`, `dynamic-wind`, `%inline-asm`, 生ポインタ計算, エスケープクロージャ, FFI/syscall, 動的ヒープ割付未証明経路）は **`RUST-EXPORT-001`** 診断を出して Fail-Closed 拒否する。

### Phase 3: O3 Uniqueness / Region ＆ Axiom `:borrow` Proof-Carrying 写像
1. [120c_uniqueness_region.scm](../../../../src/frontends/scheme/120c_uniqueness_region.scm) の `analyze-uniqueness-program` / `analyze-regions-program` および [typed_lir.scm](../../../../src/axiom/typed_lir.scm) の `axiom-lookup-lir-contract`（`:borrow` `ro`/`rw`, `:reg-types`, `:decreases`）を参照する。
2. 借用・一意性不変条件を Rust の引数型・所有権へ写像する（`ro` → `&[u8]`, `rw`/exclusive → `&mut [u8]`, 非エスケープ領域 → スタック局所変数）。
3. 各公開関数へサニタイズ済みの Proof-Carrying `///` ドキュメントコメント（O3 一意性／リージョン判定結果、Axiom `:borrow` / `:decreases` 契約、Self-SAST/境界安全保証項目）を出力する。

### Phase 4: ドライバ・モジュラービルド・アテステーション統合
1. [sources.mk](../../../../mk/sources.mk) に `BACKEND_RUST_PASSES = src/backends/rust/190_backend_rust.scm` を定義して `BACKEND_MULTI_TOOLS_PASSES` のみへ追加し、[compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm) に `(include ...)`、[module_header.scm](../../../../src/core/module_header.scm) に公開関数エクスポートを追加する。
2. [driver.scm](../../../../src/driver/driver.scm) に `--target=rust-lib` を接続する：
   - `proteus export --target=rust-lib -o <crate-dir> --module-name <mod> [--dce-output] [--self-sast] [--verify-proofs] [--emit-attestation] <input.scm>`
   - `%driver-safe-export-path?` でパス検証後、`sys-mkdir`（シェル非経由）で `<crate-dir>` と `<crate-dir>/src` を作成し、`Cargo.toml` と `src/lib.rs` を `%driver-write-text-file` で書き出す。
   - `--emit-attestation` 指定時は `src/lib.rs` の SHA-256 を検証・記録する（既存の Fail-Closed ポリシーを再利用）。

### Phase 5: E2E 差分検証 ＆ セキュリティ負例スイート
1. [test_rust_lib_export.sh](../../../../tests/backend/test_rust_lib_export.sh) を作成し、[test_compiler.mk](../../../../mk/test_compiler.mk) に `test_rust_lib_export` を登録する：
   - [discount_rules.scm](../../../../examples/export/discount_rules.scm) および拡張フィクスチャ（未使用ヘルパ DCE 確認、`f64`/`bool`/`i32`/`u64`、Fuel 枯渇、`BufferTooSmall`、ゼロ除算/`i64::MIN / -1`）を出力。
   - `grep -w unsafe src/lib.rs` で `unsafe` ゼロ件および `#![forbid(unsafe_code)]` / `#![no_std]` 宣言を検証。
   - `rustc --crate-type=lib --edition=2021 -D warnings src/lib.rs`（`no_std` 単体）および `RUSTFLAGS="-D warnings" cargo test` を実行（`cargo clippy` 導入時は `cargo clippy --all-targets -- -D warnings` も実行）。
   - `eval_discount` / `checksum_bytes` / `echo_bytes` の全境界ケース（`tier=0/1/2`、空/複数バイト列、エラーコード）が `--target=shared` C ライブラリおよび Proteus ランタイム（`<lir-vm>`）と 100% 一致することを検証。
   - 負例テスト：CWE-22（`..` 出力パス拒否）、CWE-20（不正 `--module-name` 拒否）、`RUST-EXPORT-001`（`call/cc` / `%inline-asm` 拒否）、および `--self-sast --emit-attestation` → `--verify-attestation` の往復検証。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `proteus export --target=rust-lib` で [discount_rules.scm](../../../../examples/export/discount_rules.scm) および多型拡張フィクスチャから `#![forbid(unsafe_code)]` / `#![no_std]` 準拠の Rust クレート（`Cargo.toml`・`src/lib.rs`・O3 Uniqueness / Axiom `:borrow` 証明コメント・ユニットテスト）が生成されること
- [x] `rustc --crate-type=lib --edition=2021 -D warnings src/lib.rs`（`no_std` 単体）および `RUSTFLAGS="-D warnings" cargo test` が警告ゼロ・無修正・`unsafe` トークンゼロで通過すること（`cargo clippy` 導入環境では `cargo clippy --all-targets -- -D warnings` も警告ゼロ）
- [x] `eval_discount`・`checksum_bytes`・`echo_bytes` および拡張境界ケース（`tier=0/1/2`、空／複数バイト、`BufferTooSmall`、`FuelExhausted`、`InvalidArg`）が `--target=shared` C ライブラリおよび `<lir-vm>` と 100% 一致すること
- [x] 未使用の内部関数および未使用ランタイムヘルパが出力 DCE により除去され、人間がレビュー可能な構造化 Rust コードとして出力されること
- [x] Fail-Closed セキュリティ負例（`RUST-EXPORT-001` による `call/cc` / `%inline-asm` / `set!` 拒否、CWE-20 不正識別子拒否、CWE-22 `..` パス拒否）および `--self-sast --emit-attestation` / `--verify-attestation` 往復が PASS すること
- [x] `bash .githooks/pre-commit`、`make verify_module_headers`、`make lint_sexpr`、`make verify_zero_gauche`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: **0 diff lines**）、`make test_rust_lib_export`、および 3 段階 `./bootstrap.sh`（`stage2 == stage3`）+ `make -j4 jit cng vm` がすべて PASS し、`proteus-codegen-preview.wasm` サイズ影響が **`+0 B`** であること

---

## 7. 実装結果・検証エビデンス

### 7.1 `make test_rust_lib_export` 全 5 グループ PASS（`rustc 1.75.0`）
- **Group 1（`discount_rules.scm` クレート生成・`#![no_std]`・`cargo test`）**: `#![forbid(unsafe_code)]`・`#![no_std]`・`unsafe` トークン `0` 件・Proof-Carrying `///` コメント・スタンドアロン `rustc --crate-type=lib --edition=2021 -D warnings`・`RUSTFLAGS="-D warnings" cargo test`（`4 passed, 0 failed`）PASS。
  - 注記: 本環境では `cargo clippy` 未導入のため条件付きスキップ（導入環境では `--all-targets -- -D warnings` を自動実行）。
- **Group 2（`--target=shared` C ライブラリとの差分一致）**: `eval_discount`（5 ベクタ）・`checksum_bytes`（4 ベクタ）・`echo_bytes`（通常／空／`BufferTooSmall = -5`）・`FuelExhausted = -3` が 100% 完全一致。
- **Group 3（拡張型・ヘルパ呼出・Axiom 契約・Export-Root DCE）**: `dead_unused_helper` 除去、`clamp_val` 保持、`contract:%arg0[64B]:ro`・`decreases:%arg0` コメント出力、`cargo test`（`5 passed, 0 failed`）、`safe_div(10, 0)`・`safe_div(i64::MIN, -1)` → `InvalidArg`、floored `modulo`・`f64` 演算すべて PASS。
- **Group 4（Fail-Closed セキュリティ負例）**: `RUST-EXPORT-001`（`call/cc`・`set!`・`%inline-asm`）、CWE-20（不正 `--module-name`）、CWE-22（`..` パストラバーサル）をすべて拒否。
- **Group 5（Proof-Carrying Attestation 往復）**: `--self-sast --emit-attestation` 生成マニフェスト（`sha256=5aad02640acd6d38...`）の `verify-attestation` 検証および 1 バイト改ざん検知（拒否）PASS。
- **ユーザー向け CLI 経路**: `./bin/proteus export --target=rust-lib --module-name discount` によるクレート生成 PASS。

### 7.2 実装時の主要設計ポイント・潜在不具合メモ
- **Rust 借用検査（E0499）回避**: `%rs-call-with-ctx` によりネストされた `ctx` 引数付き呼び出しの全引数を事前 `let _a0 = ...;` へ退避し、多重可変借用を構造的に排除。
- **Wasm 予算保護**: [190_backend_rust.scm](../../../../src/backends/rust/190_backend_rust.scm) は `BACKEND_MULTI_TOOLS_PASSES` のみへ登録し、`WASM_CODEGEN_PREVIEW_SRCS` / `WASM_COMPILER_SRCS` へのサイズ影響は **`+0 B`**。
- **副作用メモ（別 Issue 推奨）**: [060_lvn.scm](../../../../src/frontends/scheme/060_lvn.scm) において、`for-each` 内クロージャが `set-car!` で書き換える `err-box` に対し、ループ前後の `(car err-box)` が CSE される既存挙動を観測。本 Issue では既存 Scheme コード生成への影響ゼロを保つため `190_backend_rust.scm` 内の `%rs-get-err` ヘルパで局所回避した。

### 7.3 品質ゲート結果
- 3 段階 `./bootstrap.sh`: **PASS**（`stage2-modular == stage3-modular`, SHA-256: `056b358b1f61e8dc349e4d9b9b811c0cf9fa225e545091dd61fe4431b1996fe5`, `bin/proteus-boot`: `15,189,128 B`）
- `make -j4 jit cng vm`: **PASS**
- `bash .githooks/pre-commit`: **PASS**（全 3 ゲート、0 エラー）
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: **0 diff lines** across 2 Scheme suites）
- `make test_verify_regression`: **PASS**（`73 passed, 0 failed`）
- `make test_export_attestation`（6/6）・`make test_export_bindings_e2e`（6/6）・`make test_c_lib_ffi_e2e`（6/6）: **ALL PASS**
