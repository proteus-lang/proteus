---
ID: 1137
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Axiom × AI 自律修復プロトコル統一（反例付き S 式診断・終了コード規約・Cogen --verify-oracle 自動差動検証）＆ ルート CLAUDE.md・エージェント開発キット整備 (ID: 1137)

## 1. 概要 / Summary
現在 [`src/driver/driver.scm`](../../src/driver/driver.scm#L820-L895) と [`src/core/diagnostic.scm`](../../src/core/diagnostic.scm) に存在する構造化診断（`--diag-format=sexpr`）、Axiom 検証、パッチ適用機能が個別フラグに分散しており、Axiom ソルバの具体反例と統合された AI 自律修復閉ループや Cogen 導出コンパイラの自動等価性検証が確立されていない。本 Issue では反例・`fix-hint` 付き統一 S 式診断プロトコル、機械可読終了コード規約、Cogen `--verify-oracle`（PEG ファザー＋参照評価器クロスチェック）、`superopt-verify` サブコマンド、および外部利用者／エージェント向けルート `CLAUDE.md` 開発キットを整備する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-25 §3 (Axiom × AI スーパーオプティマイザ閉ループの製品化)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md#3-柱-2-axiom--ai-スーパーオプティマイザ閉ループの製品化dsn-33-46-拡張)
  - [DSN-33-46 §5.2 / §6 (内蔵証明検証器 Axiom ＆ Phase V5)](../designs/DSN-33-46-proteus_embedded_proof_verifier_and_relational_equivalence_architecture.md)
  - [DSN-33-42 (LIR 実行可能形式意味論 ＆ 参照 VM)](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [REQ-01 (REQ-FR-07)](../requirements/REQ-01-system_requirements.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [diagnostic.scm](../../src/core/diagnostic.scm)
- [ ] [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm), [symexec.scm](../../src/axiom/equiv/symexec.scm), [prefilter.scm](../../src/axiom/equiv/prefilter.scm), [audit.scm](../../src/axiom/equiv/audit.scm)
- [ ] [cogen.scm](../../src/workbench/cogen.scm), [fuzzer.scm](../../src/peg/fuzzer.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] `CLAUDE.md`（ルート新設）, `docs/AI_AGENT_GUIDE.md`（新設）
- [ ] `tests/axiom/`, `tests/workbench/` 関連テスト

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle`

1. （`polish-issue` にて統一 `(diagnostic ...)` スキーマ・終了コード規約・`--verify-oracle`・`superopt-verify`・`CLAUDE.md` テンプレート詳細を確定する）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `--diag-format=sexpr` 時に Axiom 反例 (`counterexample`) と `fix-hint` が統一 S 式形式で出力され、規定の終了コード（`0`–`4`）が返却されること。
- [ ] `proteus cogen --verify-oracle` が PEG ファザー生成ケースで参照評価器と導出ネイティブバイナリを自動差動検証できること。
- [ ] `superopt-verify` 一気通貫フロー（等価性検証→監査→パッチ適用→ベンチゲート）およびルート `CLAUDE.md` 開発キットの動作テストが PASS すること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）を PASS すること。
