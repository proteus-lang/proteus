---
ID: 1333
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Proof-Carrying Safe Rust ソース輸出バックエンド（--target=rust-lib: O3 Uniqueness / Axiom :borrow 写像による #![forbid(unsafe_code)]・no_std クレート生成） (ID: 1333)

## 1. 概要 / Summary
既存の C 輸出（[160c_c_export.scm](../../src/backends/c/160c_c_export.scm)）や一般的な C→Rust トランスパイラ（`c2rust` 等）は低水準ポインタ操作を含むため、生成コードが `unsafe` ブロックだらけになり、受け入れ先 Rust チームのレビュー・保守・`no_std` 組込み導入の妨げになる。

一方 Proteus はすでに、**Phase O3 の静的一意性・領域推論（[120c_uniqueness_region.scm](../../src/frontends/scheme/120c_uniqueness_region.scm) / [Issue #1299](./closed/1000-1499/1299-opt-o3-static-uniqueness-fbip-and-region-inference.md)）**、**Axiom の `:borrow (ro/rw)`・境界証明（[typed_lir.scm](../../src/axiom/typed_lir.scm)）**、および**高水準構造化ソース輸出＋出力 DCE（[180c_scheme_high.scm](../../src/backends/scheme/180c_scheme_high.scm) / [180d_scheme_lib.scm](../../src/backends/scheme/180d_scheme_lib.scm) / [Issue #1308](./closed/1000-1499/1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)）** を備えている。

本 Issue ではこれらを活用し、SAST / Axiom 検証済みロジックを **`#![forbid(unsafe_code)]` かつ `#![no_std]` 準拠のクリーンな Rust クレート**（`Cargo.toml`・`src/lib.rs`・Axiom 証明コメント・`cargo test` 一致検証ハーネス同梱）として納品できる `--target=rust-lib` バックエンドを構築する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械 LIR・マルチターゲットバックエンドアーキテクチャ](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1299 (Phase O3: 静的一意性解析・FBIP・リージョン推論)](./closed/1000-1499/1299-opt-o3-static-uniqueness-fbip-and-region-inference.md)
  - [Issue #1308 (バックエンド出力 DCE Phase 1)](./closed/1000-1499/1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)
- 関連 Issue:
  - [Issue #1334 (Zero-cgo Pure Go ソース輸出バックエンド)](./1334-zero-cgo-pure-go-source-export-backend.md)
  - [Issue #1337 (Export 層クロスバックエンド差分オラクル)](./1337-export-layer-cross-backend-differential-oracle.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/backends/rust/190_backend_rust.scm`（新規：構造化 Safe Rust エミッタ＆クレート生成）
- [ ] [export_abi.scm](../../src/backends/common/export_abi.scm)
- [ ] [120c_uniqueness_region.scm](../../src/frontends/scheme/120c_uniqueness_region.scm)
- [ ] [typed_lir.scm](../../src/axiom/typed_lir.scm)
- [ ] [135_lir_dce.scm](../../src/lir/135_lir_dce.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] `tests/backend/test_rust_lib_export.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1333-proof-carrying-safe-rust-export`

> （`polish-issue` フェーズで詳細化予定）

1. `(define-export ...)` サブセット（整数・浮動小数・`bytes-slice` → `&[u8]`・`bytes-out` → `&mut [u8]`・`status-i32` → `Result<..., ProteusError>`・構造化制御フロー・ローカルリージョン）を対象に、`#![forbid(unsafe_code)]` / `#![no_std]` で完結する Rust IR → ソースエミッタを設計する。
2. O3 Uniqueness / Region 情報と Axiom `:borrow` 情報を Rust の所有権・不変/可変スライス借用および境界チェック済みインデキシングへ写像し、未サポート構造（生ポインタ計算等）は安全に Fail-Closed 拒否（または明示診断）する。
3. 生成クレートに対し `rustc` / `cargo test` / `cargo clippy -- -D warnings` および `<lir-vm>` 差分一致を検証する E2E テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `proteus export --target=rust-lib` で `discount_rules.scm` 等の検証済みモジュールから `#![forbid(unsafe_code)]` / `#![no_std]` 準拠の Rust クレートが生成されること
- [ ] 生成コードが `cargo test` および `clippy`（警告ゼロ）を無修正で通過し、`<lir-vm>`・C 共有ライブラリと結果が完全一致すること
- [ ] 未使用ランタイム関数が出力 DCE により除去され、人間がレビュー可能な構造化 Rust コードとして出力されること
- [ ] `make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
