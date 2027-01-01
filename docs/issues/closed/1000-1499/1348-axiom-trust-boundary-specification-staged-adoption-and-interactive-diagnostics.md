---
ID: 1348
種別: Feature
優先度: High
ステータス: Closed
完了日: 2027-01-01
---

# [FEAT/ENH] Axiom 信頼境界（TCB / 非保証範囲）正式仕様化・段階的検証レベル CLI（--axiom-level=0..3）＆ AI 自己修復 (diagnostic ...) プロトコル統一 (ID: 1348)

## 1. 概要 / Summary
Axiom の設計思想は「コンパイラ全体を丸ごと形式証明するのではなく、極小 TCB と急所（意味論・停止性・境界安全・最適化等価性）に数学的保証を打ち込み、**保証しない範囲（無限ループ・外部ツールチェイン・仕様意図の正しさ等）を明確に線引きする**」ことにある。

本 Issue では以下を整備し、人間と AI エージェント双方が迷わず Axiom を段階導入できる UX とガバナンスを完成させた。
1. **段階的検証プロファイル CLI (`--axiom-level=0|1|2|3`)**: `proteus build` / `proteus-cc` 双方で Level 0〜3 を一元マッピングし、CWE-20 Fail-Closed (`DRV-AXIOM-001`) で検証。
2. **統一 AI 自己修復 S 式プロトコル (`--diagnostic-format=human|sexpr|sexpr-pretty|sarif`)**: `cut-point` フィールドの追加、`proof-report-error!` の既定 `phase`/`ast-path`/`fix-hint` 付与、`PROOF-CUTPOINT-FAIL` のカットポイント添付、および CLI 厳格検証 (`DRV-DIAG-001`) を実装。
3. **信頼境界・非保証範囲の正式仕様書**: [guide_axiom_verification.md](../../../guides/guide_axiom_verification.md) を新規作成し、TCB 4 ファイル構成・保証範囲・明示的非保証範囲・段階導入手順・統一 S 式スキーマを公式仕様化。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [guide_axiom_verification.md（信頼境界・段階導入ガイド）](../../../guides/guide_axiom_verification.md)
  - [Issue #1137 (Unify Axiom AI Repair Protocol & Cogen Differential Oracle)](./1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)
  - [diagnostic.scm](../../../../src/core/diagnostic.scm)
  - [proof_verifier.scm](../../../../src/axiom/proof_verifier.scm)
- 連携 Issue:
  - [Issue #1328 (Proof-Carrying ABI マニフェスト)](./1328-proof-carrying-abi-attestation-manifest-export.md)
  - [Issue #1339 (define/verified 篩型契約 DSL)](./1339-axiom-define-verified-refinement-types-and-hybrid-bce.md)
  - [Issue #1347 (外部独立監査向け Proof Certificate 輸出 ＆ TCB ラチェット)](../../1347-axiom-lean4-and-lrat-independent-certificate-export-audit.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [proof_verifier.scm](../../../../src/axiom/proof_verifier.scm)
- [x] [diagnostic.scm](../../../../src/core/diagnostic.scm)
- [x] [module_header.scm](../../../../src/core/module_header.scm)
- [x] [driver.scm](../../../../src/driver/driver.scm)
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm)
- [x] [test_ai_repair_protocol.scm](../../../../tests/axiom/test_ai_repair_protocol.scm)
- [x] [test_axiom_levels_and_diagnostics.sh](../../../../tests/axiom/test_axiom_levels_and_diagnostics.sh)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [guide_axiom_verification.md](../../../guides/guide_axiom_verification.md)

---

## 4. 実装内容 / Implementation Summary
Branch: `feat/1348-axiom-trust-boundary-and-staged-cli`

1. **[diagnostic.scm](../../../../src/core/diagnostic.scm)**: `*diagnostic-cut-point-table*`・`diagnostic-set-cut-point!`・`diagnostic-cut-point` を追加、`reset-diagnostic-state!` 初期化、`%build-diagnostic-sexpr` へ `(cut-point ...)` 出力を追加。CWE-20 厳格パーサ `parse-diagnostic-format-str` を追加（`set-diagnostic-format-mode!` の既存互換性は維持）。
2. **[proof_verifier.scm](../../../../src/axiom/proof_verifier.scm)**: `*axiom-verification-level*`・`axiom-level`・`parse-axiom-level-str`・`set-axiom-level!`・`axiom-level-summary`・`axiom-trust-boundary-summary` を追加し、`print-proof-stats-report` に `axiom-level=<N>` を出力。`proof-report-error!` で `phase`/`ast-path`/`fix-hint` を自動付与し、`%equiv-report-cutpoint!` により全 4 箇所の `PROOF-CUTPOINT-FAIL` 診断へ `cut-point` を付与。コア TCB 4 ファイル（計 1,473 行）は無変更。
3. **[module_header.scm](../../../../src/core/module_header.scm)**: 追加した公開シンボル 10 件をエクスポート。
4. **[driver.scm](../../../../src/driver/driver.scm) ＆ [c_driver.scm](../../../../src/driver/c_driver.scm)**: `--axiom-level=<0..3>` / `--axiom-level <0..3>`（`DRV-AXIOM-001`）・`--diagnostic-format=<mode>` / `--diagnostic-format <mode>` / `--diag-format=<mode>`（`DRV-DIAG-001`）を実装し、`driver.scm` の Polyglot `proteus-cc` 呼び出しへ `--axiom-level=<N>` を転送。
5. **[guide_axiom_verification.md](../../../guides/guide_axiom_verification.md)**: TCB 4 ファイル（1,473 行）・保証範囲・非保証範囲・4 段階導入 CLI（`proteus build` / `proteus-cc` / `proteus verify --model-boundary`）・統一 S 式スキーマ・終了コード `0..4` を文書化。
6. **[test_ai_repair_protocol.scm](../../../../tests/axiom/test_ai_repair_protocol.scm) / [test_axiom_levels_and_diagnostics.sh](../../../../tests/axiom/test_axiom_levels_and_diagnostics.sh) / [test_compiler.mk](../../../../mk/test_compiler.mk)**: 単体 Group 5 および CLI E2E 17 チェックを追加・登録。

---

## 5. 検証結果 / Verification Results (DoD)
- [x] `make test_ai_repair_protocol`: **PASS**（Groups 1–5）
- [x] `make test_axiom_levels_and_diagnostics`: **17/17 PASS**（`proteus build` / `proteus verify --model-boundary` / `proteus-cc`、CWE-20 `DRV-AXIOM-001` / `DRV-DIAG-001` 拒否確認）
- [x] `make verify_kernel_boundary`: **PASS**（`bin/proteus=0`, `bin/proteus-vm=0`, 0 upward refs）
- [x] `make verify_zero_gauche`: **PASS**
- [x] `make lint_sexpr verify_module_headers`: **PASS**（804 ファイル均衡、0 errors）
- [x] `./bootstrap.sh && make -j4 jit cng vm && make sync_public_claims`: **PASS**（Stage 0a 0 violations, Stage 0b PASS, Stage 0c **83/83 PASS**, 全 18 モジュール + `stage2-modular == stage3-modular` SHA-256 `0fa9c24878f481c40658e136c137444dfe9f1b00b299aad305ba53b4324b9e1d`, `15,871,808 B`）
- [x] `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: 0 diff lines across 2 Scheme suites, baseline=`13ae764`, engine=`gosh`）
- [x] `make test_verify_regression`: **73/73 PASS**
- [x] `bash .githooks/pre-commit`（`verify_md_links` を含む）: コミット前に確認
