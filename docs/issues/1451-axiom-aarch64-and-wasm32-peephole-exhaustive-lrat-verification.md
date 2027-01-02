---
ID: 1451
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] AArch64（NEON 含む）＆ Wasm32 バックエンド Peephole 規則への Axiom LRAT 網羅等価性検証ゲート横展開 (ID: 1451)

## 1. 概要 / Summary
#1344 で [obs_spec.scm](../../src/axiom/equiv/obs_spec.scm)・`verify_text`・`analyze_diff` は AArch64 / Wasm32 / Win64 / Darwin ARM64 に対応済みだが、#1346 の全規則 LRAT 網羅検証（`verify_all_peephole_rules_axiom`）は主に x86-64 / 共通規則が中心に留まっている。AArch64（NEON 含む）および Wasm32 バックエンドの Peephole・命令選択規則にも同様の LRAT 網羅等価性検証ゲートを横展開し、全主要ターゲットで「証明済み最適化規則のみ受理」する一貫した保証を実現する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md](../designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
  - [Issue #1344 (obs_spec Wasm32 and Cross-OS ABI Templates)](closed/1000-1499/1344-axiom-obs-spec-wasm32-and-cross-os-abi-templates.md)
  - [Issue #1346 (PCO Compiler Pass Integration for O4/O5/Codegen)](closed/1000-1499/1346-axiom-pco-compiler-pass-integration-for-o4-o5-and-codegen.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [obs_spec.scm](../../src/axiom/equiv/obs_spec.scm)
- [ ] [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm)
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] `src/backends/aarch64/`（Peephole・NEON 規則抽出・検証対象確認）
- [ ] `src/backends/wasm/`（Wasm32 Peephole・命令選択規則抽出・検証対象確認）
- [ ] `tests/axiom/`（AArch64 / Wasm32 網羅検証テスト・反例変異テスト）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1451-axiom-aarch64-wasm32-peephole-lrat-gate`

1. <!-- polish-issue フェーズで詳細化 -->

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] <!-- polish-issue フェーズで詳細化 -->
