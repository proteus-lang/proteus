---
ID: 1392
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Typed `L_mir_ssa` からの Wasm32 ネイティブ型付きローカル ＆ クリーン Portable C 直接降格 (ID: 1392)

## 1. 概要 / Summary
現在、Wasm32 バックエンド（[170b_wasm_isel.scm](../../src/backends/wasm/170b_wasm_isel.scm)）および Portable C バックエンド（[160b_c_isel.scm](../../src/backends/c/160b_c_isel.scm)）は、無型の物理役割レジスタ機械 LIR（`%ret`, `%arg0`..`%sp`, `%f0`..`%f15`）を入力として受けている。その結果、厳格型付きターゲットである Wasm32 でも全 GPR をグローバル `i64`、XMM 上位 64-bit を線形メモリ（`*wasm-rt-xmm-hi-base*`）でエミュレートしており、Portable C でも汎用 `uint64_t` レジスタとビットキャストが多発している。

本 Issue では、[Issue #1388](./closed/1000-1499/1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md) / [Issue #1389](./closed/1000-1499/1389-verify-mir-ssa-strict-type-checker-and-mutation-dast.md) で整備した Strict Typed `L_mir_ssa` の `(%reg mty x)` を直接消費する経路を追加し、Wasm32 へはネイティブ型付きローカル（`i32` / `i64` / `f32` / `f64` / オプション `v128`）、Portable C へは `int32_t` / `uint64_t` / `float` / `double` の自然な型付き C ローカル変数を直接出力する（既存の非 SSA 入力経路は後方互換として維持）。

---

## 2. トレーサビリティ / Traceability
- 前提 Issue:
  - [Issue #1388 (機械型語彙 SSOT 統一 ＆ `L_mir_ssa` Strict Typed スキーマ化)](./closed/1000-1499/1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md)
  - [Issue #1389 (`verify-mir-ssa` 厳格型検査 ＆ ミューテーション DAST 連動)](./closed/1000-1499/1389-verify-mir-ssa-strict-type-checker-and-mutation-dast.md)
- 関連資料 ＆ 連携 Issue:
  - [DSN-33-13 型付き機械語 LIR ＆ 多重バックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 Zero-Friction FFI ＆ Wasm 輸出工場設計書](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1331 (Portable C マルチ OS 対応)](./closed/1000-1499/1331-portable-c-backend-multi-os-typed-osal-kqueue-winsock2.md)
  - [Issue #1336 (Wasm Component Model WIT 輸出)](./closed/1000-1499/1336-wasm-component-model-wit-export-target.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [170b_wasm_isel.scm](../../src/backends/wasm/170b_wasm_isel.scm) / [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm) / [170c_wasm_wat.scm](../../src/backends/wasm/170c_wasm_wat.scm)（`(%reg mty x)` → ネイティブ Wasm 型付きローカル割り当て・Wasm SIMD `v128` 拡張オプション）
- [ ] [160b_c_isel.scm](../../src/backends/c/160b_c_isel.scm) / [160_backend_c.scm](../../src/backends/c/160_backend_c.scm)（`(%reg mty x)` → 型付き C99 ローカル変数出力・不要キャスト削減）
- [ ] [170d_wasm_pipeline.scm](../../src/backends/wasm/170d_wasm_pipeline.scm)（スリム Wasm コンパイラのサイズ予算維持確認）
- [ ] `tests/backend/` ＆ `tests/c99/`（`<lir-vm>` × x86-64 × Typed Wasm32 × Typed Portable C 差動オラクル検証追加）

---

## 4. 実装方針 / Implementation Plan
<!-- polish-issue フェーズで詳細なローカル割当・`%block` パラメータ変換・Wasm バイナリサイズ評価計画を確定する -->
Target Branch: `feat/1392-typed-mir-wasm32-and-portable-c-lowering`

1. （`polish-issue` で詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
<!-- polish-issue フェーズで具体的な Wasm/C 品質・サイズ・性能基準を確定する -->
- [ ] Typed `L_mir_ssa` 入力に対して Wasm32 がネイティブ型付きローカル（`i32`/`i64`/`f32`/`f64`）を、Portable C が型付き C ローカル変数を直接出力し、4-way 差動オラクルで 100% 一致すること
- [ ] `test_backend_opcode_conformance`・`test_backend_4way_diff`・Wasm テスト群および Proteus 5 大品質ゲートが 100% PASS すること
