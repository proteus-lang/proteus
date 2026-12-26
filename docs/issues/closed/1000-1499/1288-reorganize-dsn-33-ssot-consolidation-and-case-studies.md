---
ID: 1288
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] DSN-33 系設計書の SSOT 統合再編（21 本 → 11 本）および docs/case_studies/ 分離（CS-01〜03） (ID: 1288)

## 1. 概要 / Summary
`docs/designs/` 配下で `DSN-33*` が 21 本（約 6,870 行 / 746 KB）まで肥大化し、4 層番台（10/20/30/40）のパンク（50 番台への溢れ）・恒久アーキテクチャ設計と外部 OSS 実証レポートの混在・同一領域の重複管理が発生していた。

本 Issue で **SSOT（Single Source of Truth）** 統合再編を完了した：
1. 外部 OSS 実証レポート 3 本（旧 `DSN-33-44` / `47` / `49`）を新設の `docs/case_studies/`（`CS-01`〜`CS-03`）へ分離。
2. 細分化・重複していた 7 本（旧 `DSN-33-25` / `43` / `45` / `46` / `48` / `50` / `51`）を各恒久正本 DSN へ統合（`DSN-33*` 合計 **21 本 → 11 本**）。
3. [MNG-01](../../../processes/MNG-01-document_ledger.md) に再膨張防止の 3 原則（新機能＝新 DSN 禁止、未実装大型構想は Issue/RFC 管理、外部 OSS 実証は `case_studies/` 専任）を明文化。
4. `docs/` 全域 + ルート `README.md` の **126 ファイル・254 リンク** を自動書き換えし、旧 DSN ファイル名への残存リンク **0 件**・コア/台帳/新規 Issue 内の壊れリンク **0 件**・絶対パス **0 件** を検証済み。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33 PROTEUS 包括設計仕様書](../../../designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
  - [MNG-01 文書管理台帳](../../../processes/MNG-01-document_ledger.md)
  - [Issue #1012 (旧 4 層再編)](./1012-reorganize-dsn-33-design-docs-into-four-layers.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [CS-01-lua_547_and_musl_self_hosting.md](../../../case_studies/CS-01-lua_547_and_musl_self_hosting.md)（旧 `DSN-33-44`）
- [x] [CS-02-gauche_0915_and_boehm_gc.md](../../../case_studies/CS-02-gauche_0915_and_boehm_gc.md)（旧 `DSN-33-47`）
- [x] [CS-03-cpython_312_c11_compilation.md](../../../case_studies/CS-03-cpython_312_c11_compilation.md)（旧 `DSN-33-49`）
- [x] [DSN-33-13](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（`DSN-33-51` 統合）
- [x] [DSN-33-14](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)（`DSN-33-50` 統合）
- [x] [DSN-33-21](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)（`DSN-33-43` 統合）
- [x] [DSN-33-22](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)（`DSN-33-25` 統合）
- [x] [DSN-33-31](../../../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)（`DSN-33-48` 統合）
- [x] [DSN-33-42](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（`DSN-33-45`・`DSN-33-46` 統合）
- [x] [DSN-33](../../../designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md) / [MNG-01](../../../processes/MNG-01-document_ledger.md) / [docs/README.md](../../../README.md)

---

## 4. 検証結果サマリー / Verification Summary (2026-12-26)
- `docs/designs/DSN-33*.md`: **11 本**（親 1 ＋ 子 10）
- `docs/case_studies/CS-*.md`: **3 本**（`CS-01`〜`CS-03`）
- 相対リンク自動更新: **126 ファイル・254 リンク** 更新済み
- 旧 DSN ファイル名への残存リンク（`docs/` + `README.md`）: **0 件**
- コア/台帳/新規 Issue 内の壊れ `DSN-33`/`CS-*` リンク: **0 件**、絶対パス: **0 件**
- `make test_r7rs_traceability`: **PASS**
- `python3 scripts/verify_public_claims.py --check`: **PASS**
- `python3 scripts/verify_pages_site.py`: **PASS**
- `make verify_zero_gauche`: **PASS**

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `docs/designs/DSN-33*.md` が 11 本、`docs/case_studies/CS-*.md` が 3 本であること
- [x] `docs/` 全域（open/closed Issue 含む）で旧 DSN ファイルへの壊れリンクが 0 件、変更 `.md` 内の絶対パスが 0 件であること
- [x] `MNG-01` に SSOT 再膨張防止規約が明文化されていること
- [x] `make test_r7rs_traceability`, `verify_public_claims.py --check`, `verify_pages_site.py`, `make verify_zero_gauche` が PASS すること
