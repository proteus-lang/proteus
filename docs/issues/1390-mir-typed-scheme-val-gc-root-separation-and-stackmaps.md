---
ID: 1390
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] `L_mir_ssa` における `scheme-val` と生機械型（`i64`/`ptr`/`raw-bits`）の静的 GC ルート分離 ＆ 型駆動スタックマップ検証 (ID: 1390)

## 1. 概要 / Summary
現行の `verify-safepoint-stackmaps`（[lir_verifier.scm](../../src/lir/lir_verifier.scm)）は、スタックスロットが GC ルートか非ルート（アンボックス値／C99 生値）かを `%store-typed` の一部型一覧（`i8..u32`, `f32`, `f64`, `raw-bits`）からのヒューリスティック除外で判定している。このため `ptr`・`i64`・`u64` とタグ付き Scheme 値 `scheme-val` を型だけで厳密分離できず、Polyglot（Scheme ↔ C99）混在関数やマルチスレッド STW GC において GC ルート漏れや非ポインタ誤トレース（CWE-704 / CWE-787）を防ぐ構造的保証が弱い。

本 Issue では、[Issue #1388](./1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md) / [Issue #1389](./1389-verify-mir-ssa-strict-type-checker-and-mutation-dast.md) を基盤とし、Scheme 降格パス（Pass 130/131）で GC 管理値を明示的な `scheme-val` 型として表現し、`131_lir_safepoint.scm` のスタックマップ生成および `verify-safepoint-stackmaps` を **`mty == 'scheme-val` に基づく完全型駆動判定** へ刷新するとともに、`scheme-val` と `i64`/`ptr`/`raw-bits` の無検査混同を `MIR-TYPE-005` で静的拒否する。

---

## 2. トレーサビリティ / Traceability
- 前提 Issue:
  - [Issue #1388 (機械型語彙 SSOT 統一 ＆ `L_mir_ssa` Strict Typed スキーマ化)](./1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md)
  - [Issue #1389 (`verify-mir-ssa` 厳格型検査 ＆ ミューテーション DAST 連動)](./1389-verify-mir-ssa-strict-type-checker-and-mutation-dast.md)
- 関連資料 ＆ 下流活用 Issue:
  - [DSN-33-13 型付き機械語 LIR ＆ 多重バックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 Zero-Friction FFI ＆ Wasm 輸出工場設計書](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1329 (Polyglot Phase F4: Scheme↔C99 言語境界越え LIR 最適化)](./1329-polyglot-phase-f4-cross-language-lir-opt-and-shadow-memory.md)
  - [Issue #1377 (Synapse M:N マルチ OS スレッド ＆ マルチスレッド STW GC)](./1377-mem-perf-synapse-mn-threads-mt-stw-gc-and-real-io-uring.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [130_lir.scm](../../src/lir/130_lir.scm) / [131_lower_managed_dialect.scm](../../src/lir/131_lower_managed_dialect.scm)（GC 管理値への `scheme-val` 型付与・明示 `%box-*`/`%unbox-*` 境界整備）
- [ ] [131_lir_safepoint.scm](../../src/lir/131_lir_safepoint.scm)（`mty == 'scheme-val` 型駆動のスタックマップビットマップ生成）
- [ ] [lir_verifier.scm](../../src/lir/lir_verifier.scm)（`verify-safepoint-stackmaps` 型駆動化 ＆ `MIR-TYPE-005` `scheme-val`↔生値混同拒否）
- [ ] [123_lir_closures.scm](../../src/lir/123_lir_closures.scm) / [127_lir_runtime.scm](../../src/lir/127_lir_runtime.scm)（ライトバリア・クロージャ環境の `scheme-val` 整合確認）
- [ ] `tests/lir/` ＆ `tests/runtime/`（Polyglot 混在・GC ストレス下での型駆動スタックマップ検証テスト追加）

---

## 4. 実装方針 / Implementation Plan
<!-- polish-issue フェーズで詳細な移行手順・Scheme コード生成互換性チェックを確定する -->
Target Branch: `feat/1390-mir-typed-scheme-val-gc-root-separation`

1. （`polish-issue` で詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
<!-- polish-issue フェーズで具体的なテスト基準を確定する -->
- [ ] `scheme-val` と `i64`/`u64`/`ptr`/`raw-bits` が `L_mir_ssa` で静的分離され、無検査混同が `verify-mir-ssa` で拒否されること
- [ ] `verify-safepoint-stackmaps` が型駆動で全 GC ルートを検証し、GC ストレステスト・Polyglot テスト・Proteus 5 大品質ゲートが 100% PASS すること
