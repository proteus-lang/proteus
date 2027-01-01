---
ID: 1348
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Axiom 信頼境界（TCB / 非保証範囲）正式仕様化・段階的検証レベル CLI（--axiom-level=0..3）＆ AI 自己修復 (diagnostic ...) プロトコル統一 (ID: 1348)

## 1. 概要 / Summary
Axiom の設計思想は「コンパイラ全体を丸ごと形式証明するのではなく、極小 TCB と急所（意味論・停止性・境界安全・最適化等価性）に数学的保証を打ち込み、**保証しない範囲（無限ループ・外部ツールチェイン・仕様意図の正しさ等）を明確に線引きする**」ことにある。

現状は多数の検証機能・フラグ（`--verify-ir` / `--proof-stats` / `--superopt-verify` / `--verify-text` / `--analyze-diff` / `--sast-rules`）が個別に増えており、利用者が「段階的にどこまで保証を有効化するか」を選びにくく、また「何が証明済みで何が信頼前提（非保証範囲）か」を統一的に参照できる正式仕様書と、AI 自己修復向けの統一 S 式 `(diagnostic ...)` スキーマ（反例・失敗 Cut-point・`ast-path`・修復ヒント）の CLI 出力統合が未完である。

本 Issue では以下を整備し、人間と AI エージェント双方が迷わず Axiom を段階導入できる UX とガバナンスを完成させる。
1. **段階的検証プロファイル CLI (`--axiom-level=0|1|2|3`)**:
   - Level 0: 無効（開発プロトタイピング）
   - Level 1: `define/total` 停止性・Fuel 免除
   - Level 2: Level 1 ＋ `define/verified` 篩型 BCE ＋ Self-SAST
   - Level 3: Level 2 ＋ `equiv-proof` / `Meets` / `security_check` / `verify_text`（フル監査）
2. **統一 AI 自己修復 S 式プロトコル (`--diagnostic-format=sexpr|sarif|human`)**: すべての Axiom 失敗（`PROOF-*` / `AXIOM-*`）で反例モデル・失敗 Cut-point・`ast-path`・決定論的修復ヒントを機械可読 S 式で返却。
3. **信頼境界・非保証範囲の正式仕様書**: TCB 一覧・信頼前提・非保証範囲・段階的導入ガイドを公式ドキュメント化し、検証レポート／証跡マニフェストへ自動明記する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1137 (Unify Axiom AI Repair Protocol & Cogen Differential Oracle)](./closed/1000-1499/1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)
  - [diagnostic.scm](../../src/core/diagnostic.scm)
  - [proof_verifier.scm](../../src/axiom/proof_verifier.scm)
- 連携 Issue:
  - [Issue #1328 (Proof-Carrying ABI マニフェスト)](./closed/1000-1499/1328-proof-carrying-abi-attestation-manifest-export.md)
  - [Issue #1339 (define/verified 篩型契約 DSL)](./closed/1000-1499/1339-axiom-define-verified-refinement-types-and-hybrid-bce.md)
  - [Issue #1347 (外部独立監査向け Proof Certificate 輸出 ＆ TCB ラチェット)](./closed/1000-1499/1347-axiom-lean4-and-lrat-independent-certificate-export-audit.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [diagnostic.scm](../../src/core/diagnostic.scm)
- [ ] [proof_verifier.scm](../../src/axiom/proof_verifier.scm)
- [ ] `docs/guides/guide_axiom_verification.md`（新規：信頼境界・非保証範囲・段階導入ガイド）
- [ ] `tests/axiom/test_axiom_levels_and_diagnostics.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1348-axiom-trust-boundary-and-staged-cli`

> （`polish-issue` フェーズで詳細化予定）

1. [driver.scm](../../src/driver/driver.scm) および [c_driver.scm](../../src/driver/c_driver.scm) に `--axiom-level=0|1|2|3`（CWE-20 Fail-Closed バリデーション付き）を追加し、各レベルの有効ゲート・タイムアウト予算・信頼境界サマリーを一元マッピングする。
2. [diagnostic.scm](../../src/core/diagnostic.scm) と [proof_verifier.scm](../../src/axiom/proof_verifier.scm) の全 `PROOF-*` / `AXIOM-*` 診断を統一 S 式フォーマット（`(diagnostic (code ...) (cwe ...) (location ...) (ast-path ...) (cut-point ...) (counterexample ...) (fix-hint ...))`）へ揃え、既存の `test_ai_repair_protocol.scm` と完全互換で強化する。
3. 信頼境界（TCB モジュール・保証範囲・明示的な非保証範囲：無限ループ／外部ツールチェイン／仕様意図）および 4 段階導入ロードマップを `docs/guides/guide_axiom_verification.md` に整備する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `--axiom-level=0|1|2|3` が `proteus` / `proteus-cc` 双方で動作し、不正レベル値が CWE-20 Fail-Closed エラーで拒否されること
- [ ] すべての `PROOF-*` / `AXIOM-*` 失敗が統一 S 式 `(diagnostic ...)`（反例・Cut-point・`ast-path`・修復ヒント入り）で出力され、パース可能・決定論的であること
- [ ] `docs/guides/guide_axiom_verification.md` に TCB・保証範囲・非保証範囲が明記され、`make verify_md_links` が 0 errors で PASS すること
- [ ] `make test_ai_repair_protocol`、`make verify_kernel_boundary`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
