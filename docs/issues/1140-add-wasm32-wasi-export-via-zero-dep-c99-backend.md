---
ID: 1140
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Zero-dep C99 ライブラリ出力経由の Wasm32 / WASI 輸出パイプライン（--target=wasm-via-c）＆ ブラウザ・エッジ実行実証 (ID: 1140)

## 1. 概要 / Summary
[Issue #1138](1138-implement-c-abi-shared-library-export-and-ffi-templates.md) で構築する `--target=c-lib`（Zero-dep C99 ライブラリ出力）を基盤とし、ブラウザや WASI エッジランタイム向けに最小コストで WebAssembly 輸出を実現する Phase 1 パイプライン `--target=wasm-via-c` を実装する。[`src/backends/c/160_backend_c.scm`](../../src/backends/c/160_backend_c.scm) の出力が 32-bit アドレス空間（ILP32 / Wasm32）および外部 libc 完全非依存（`wasm32-unknown-unknown` / WASI）制約に適合することを保証し、ブラウザ JS および WASI ランタイムでの E2E 実行テストを整備する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 §4.1 (Phase 1: Zero-dep C99 経由輸出 `--target=wasm-via-c`)](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md#41-phase-1-zero-dep-c99-経由輸出targetwasm-via-c)
  - [DSN-33-13 (型付き機械語 LIR ＆ 多重ターゲットバックエンド)](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-31 (Zero-libc ベアメタルランタイム)](../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [160_backend_c.scm](../../src/backends/c/160_backend_c.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] `examples/export/wasm/`（ブラウザ JS / WASI 検証サンプル新設）
- [ ] `tests/backend/` Wasm32 C99 互換テスト

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1140-add-wasm32-wasi-export-via-zero-dep-c99-backend`

1. （`polish-issue` にて ILP32 ポインタ/Tagged 値制約・`clang --target=wasm32*` 連携フラグ・JS/WASI テスト詳細・DoD を確定する）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `--target=c-lib` 出力コードが `wasm32-unknown-unknown`（freestanding）および WASI で警告・外部 libc 依存ゼロでビルドできること。
- [ ] `proteus build --target=wasm-via-c` が動作し、`examples/export/wasm/` で `(define-export ...)` 関数呼び出し＋境界エラー返却が往復検証されること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）を PASS すること。
