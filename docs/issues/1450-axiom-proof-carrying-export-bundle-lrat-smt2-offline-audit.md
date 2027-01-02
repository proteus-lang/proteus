---
ID: 1450
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Proof-Carrying Export 統合バンドル（--emit-proof-bundle: LRAT 証明書＋SMT-LIB2 VC＋信頼境界サマリ同梱 ＆ 外部チェッカ独立オフライン監査） (ID: 1450)

## 1. 概要 / Summary
現状、輸出工場（#1338）・`.proteus-attestation.json`（[export_attestation.scm](../../src/backends/common/export_attestation.scm)）・LRAT / Lean 4 証明書輸出（[cert_export.scm](../../src/axiom/cert_export.scm)）・SMT-LIB2 VC 輸出（[smtlib2_export.scm](../../src/axiom/smtlib2_export.scm)）が個別に存在している。`proteus build --target=shared|wasm|go-lib|rust-lib --axiom-level=3 --emit-proof-bundle` を整備し、出荷アーティファクトに LRAT 証明書・SMT-LIB2 VC・信頼境界サマリ・チェックサム一覧を統合バンドルすることで、利用側が Proteus 本体を保持せずに外部独立チェッカ（`lrat-check` / `cake_lpr` / Z3 等）だけでオフライン監査できるワークフローを完成させる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [guide_axiom_verification.md](../guides/guide_axiom_verification.md)
  - [Issue #1338 (Direct Cogen Export Factory E2E Showcase)](closed/1000-1499/1338-direct-cogen-export-factory-e2e-showcase-pipeline.md)
  - [Issue #1347 (Independent Certificate Export and TCB Ratchet Gate)](closed/1000-1499/1347-axiom-lean4-and-lrat-independent-certificate-export-audit.md)
  - [Issue #1360 (Optional SMT-LIB2 Exporter and Crosscheck Harness)](closed/1000-1499/1360-axiom-equiv-optional-smtlib2-exporter-and-crosscheck.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [export_attestation.scm](../../src/backends/common/export_attestation.scm)
- [ ] [cert_export.scm](../../src/axiom/cert_export.scm)
- [ ] [smtlib2_export.scm](../../src/axiom/smtlib2_export.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [ship_factory.sh](../../examples/factory_showcase/ship_factory.sh)
- [ ] `tests/axiom/`・`tests/backend/`（バンドル整合性・改ざん検出・オフライン監査 E2E テスト）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1450-axiom-proof-carrying-export-bundle`

1. <!-- polish-issue フェーズで詳細化 -->

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] <!-- polish-issue フェーズで詳細化 -->
