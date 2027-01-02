---
ID: 1447
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Axiom テスト群（test_axiom_all / verify_tcb_ratchet）の CI 必須ゲート昇格 ＆ 外部 SMT ソルバ（Z3）交差検証ジョブ常設 (ID: 1447)

## 1. 概要 / Summary
現状の [ci.yml](../../.github/workflows/ci.yml) で実行されている Axiom 検証は主に `test_axiom_kernel` に限定されており、`verify_tcb_ratchet`・`test_pass_hybrid_tv`・`test_axiom_rewrite_lemmas`・`test_axiom_smtlib2_export`・`test_axiom_superopt_loop`・`test_pco_o4_o5_superopt_e2e` などの重要ゲートが CI 必須チェックに含まれていない。集約ターゲット `make test_axiom_all` を新設して CI 必須ゲートへ昇格させ、さらに外部ソルバ（Z3 / Bitwuzla）導入環境での [smtlib2_export.scm](../../src/axiom/smtlib2_export.scm) 交差検証ジョブを常設して TCB・ソルバ健全性の退行を継続監視する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [guide_axiom_verification.md](../guides/guide_axiom_verification.md)
  - [Issue #1347 (Independent Certificate Export and TCB Ratchet Gate)](closed/1000-1499/1347-axiom-lean4-and-lrat-independent-certificate-export-audit.md)
  - [Issue #1360 (Optional SMT-LIB2 Exporter and Crosscheck Harness)](closed/1000-1499/1360-axiom-equiv-optional-smtlib2-exporter-and-crosscheck.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [ci.yml](../../.github/workflows/ci.yml)
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [test_suites.mk](../../mk/test_suites.mk)
- [ ] [test_axiom_smtlib2_export.sh](../../tests/axiom/test_axiom_smtlib2_export.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1447-axiom-ci-gate-and-smt-crosscheck`

1. <!-- polish-issue フェーズで詳細化 -->

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] <!-- polish-issue フェーズで詳細化 -->
