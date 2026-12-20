---
ID: 1137
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-20
---

# [FEAT/ENH] Axiom × AI 自律修復プロトコル統一（反例付き S 式診断・終了コード規約・Cogen --verify-oracle 自動差動検証）＆ ルート CLAUDE.md・エージェント開発キット整備 (ID: 1137)

## 1. 概要 / Summary
[`src/driver/driver.scm`](../../../src/driver/driver.scm) と [`src/core/diagnostic.scm`](../../../src/core/diagnostic.scm) に分散していた構造化診断（`--diag-format=sexpr`）、Axiom 検証、パッチ適用機能を統一し、以下を実装した。
1. [`diagnostic.scm`](../../../src/core/diagnostic.scm) に専用の `phase` / `counterexample` フィールドを追加し、[`proof_verifier.scm`](../../../src/axiom/proof_verifier.scm) の BV 反例・カーネル拒否診断を分離出力化。
2. 機械可読終了コード規約（`0`=成功, `1`=一般エラー, `2`=Axiom/差動オラクル失敗, `3`=Self-SAST/CWE 違反, `4`=モデル境界外/資源上限）を標準化。
3. [`src/workbench/cogen.scm`](../../../src/workbench/cogen.scm) に決定論境界値＋LCG 疑似乱数による `--verify-oracle [--fuzz-cases N]` 自動差動検証を実装。
4. `proteus verify superopt <bundle>` 統合オーケストレーションおよび外部利用者／AI エージェント向けルート [`CLAUDE.md`](../../../CLAUDE.md)・[`docs/AI_AGENT_GUIDE.md`](../../AI_AGENT_GUIDE.md) を整備。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-25 §3 (Axiom × AI スーパーオプティマイザ閉ループの製品化)](../../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md#3-柱-2-axiom--ai-スーパーオプティマイザ閉ループの製品化dsn-33-46-拡張)
  - [DSN-33-46 §5.2 / §6 (内蔵証明検証器 Axiom ＆ Phase V5)](../../designs/DSN-33-46-proteus_embedded_proof_verifier_and_relational_equivalence_architecture.md)
  - [DSN-33-42 (LIR 実行可能形式意味論 ＆ 参照 VM)](../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [REQ-01 (REQ-FR-07)](../../requirements/REQ-01-system_requirements.md)
  - 前提完了 Issue:
    - [Issue #1134 (Zero-Gauche Direct Cogen ＆ `(proteus workbench)`)](1134-realize-zero-gauche-direct-cogen-and-workbench-library.md)
    - [Issue #1135 (`examples/dsl/mini_rules/` ＆ 統一 `proteus` サブコマンド)](1135-add-30min-verified-dsl-tutorial-and-unified-cli-entry.md)
    - [Issue #1136 (`README.md`・`site/index.html` 刷新 ＆ `VERIFIED_MANIFEST.md`)](1136-reposition-readme-site-as-verified-language-workbench-and-sync-hashes.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/core/diagnostic.scm](../../../src/core/diagnostic.scm)
- [x] [src/axiom/proof_verifier.scm](../../../src/axiom/proof_verifier.scm)
- [x] [src/workbench/cogen.scm](../../../src/workbench/cogen.scm)
- [x] [src/driver/driver.scm](../../../src/driver/driver.scm), [src/driver/jit.scm](../../../src/driver/jit.scm), [src/driver/cli_common.scm](../../../src/driver/cli_common.scm)
- [x] [CLAUDE.md](../../../CLAUDE.md)（ルート新設）, [docs/AI_AGENT_GUIDE.md](../../AI_AGENT_GUIDE.md)（新設）, [docs/README.md](../../README.md), [MNG-01-document_ledger.md](../../processes/MNG-01-document_ledger.md)
- [x] [tests/axiom/test_ai_repair_protocol.scm](../../../tests/axiom/test_ai_repair_protocol.scm)（新設）, [tests/workbench/test_cogen_verify_oracle.sh](../../../tests/workbench/test_cogen_verify_oracle.sh)（新設）, [mk/test_compiler.mk](../../../mk/test_compiler.mk), [Makefile](../../../Makefile)
- [x] シード更新に伴うハッシュ同期: [README.md](../../../README.md), [SECURITY.md](../../../SECURITY.md), [site/index.html](../../../site/index.html), [benchmarks/VERIFIED_MANIFEST.md](../../../benchmarks/VERIFIED_MANIFEST.md)

---

## 4. 実装内容 / Implementation Summary
Target Branch: `feat/1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle`

- **4.1 統一 S 式診断スキーマ (`src/core/diagnostic.scm`, `src/axiom/proof_verifier.scm`)**: `*diagnostic-phase-table*` / `*diagnostic-counterexample-table*` を追加し、`%build-diagnostic-sexpr` で `(phase ...)`・`(counterexample ...)`・`(fix-hint ...)` を出力。
- **4.2 終了コード規約 (`0..4`)**: `*axiom-last-failure-exit-code*` と `%equiv-report-structured!` を導入し、BV 反例 / `path-mismatch` → `2`、`security-violation` / `--audit-only` 違反 → `3`、`budget-exceeded` / ベンチゲート失敗 → `4`、一般エラー → `1` を返却。
- **4.3 Cogen 自動差動オラクル (`src/workbench/cogen.scm`)**: `%cogen-host-eval-ast`・`%cogen-oracle-gen-cases`（`1..1000` クランプ）・`cogen-run-differential-oracle!` を実装し、ELF64 実行 / 残余 `.scm` 評価と参照 AST 評価を比較。不一致時は `AXIOM-ORACLE-MISMATCH`＋exit `2`。
- **4.4 `superopt-verify` 統合 (`src/axiom/proof_verifier.scm`, `src/driver/{driver,jit,cli_common}.scm`)**: `proof-superopt-verify-file`（`audit-axioms=#t`, `fresh=#t` 強制 → 任意ベンチゲート → 任意パッチ適用）を `proteus verify superopt` / `proteus superopt-verify` に接続。
- **4.5 開発キット**: ルート `CLAUDE.md` および `docs/AI_AGENT_GUIDE.md` を新設し、`docs/README.md`・`MNG-01-document_ledger.md` を同期。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `--diag-format=sexpr` 時に Axiom 反例 (`counterexample`)・`phase`・`fix-hint` が統一 S 式形式で出力され、規定の終了コード（`0`–`4`）が返却されること。
- [x] `proteus cogen --verify-oracle [--fuzz-cases N]` が決定論的境界値＋疑似乱数ケースで参照評価器と導出ネイティブバイナリを自動差動検証できること（ELF64 40/40・残余 `.scm` 30/30 PASS）。
- [x] `proteus verify superopt <bundle>` 一気通貫フロー（`audit-axioms` + `fresh` 等価性検証 → 任意ベンチゲート → パッチ適用）が動作し、失敗時に規定終了コードを返すこと（valid `exit=0`, invalid `exit=2` + `(phase ...)`/`(counterexample ...)`）。
- [x] ルート [`CLAUDE.md`](../../../CLAUDE.md) および [`docs/AI_AGENT_GUIDE.md`](../../AI_AGENT_GUIDE.md) が新設され、[docs/README.md](../../README.md)・[MNG-01-document_ledger.md](../../processes/MNG-01-document_ledger.md) と相対パスのみで同期されていること。
- [x] 必須品質ゲートを全件 PASS すること:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr` (524 files, 27/27) — PASS
  - `make test_r7rs_traceability` (168 `.sld` + 67 `.scm`) — PASS
  - `make check_scheme_no_diff` (0 diff lines) — PASS
  - `./bootstrap.sh` (`stage2-modular == stage3-modular`, SHA-256: `b4f8f98e61c89e83366efa20bafb5c89d299e697241a09c70542dd714dabf8c1`) — PASS
  - `make -j4 jit cng vm` — PASS
  - `make verify_public_claims` & `python3 scripts/verify_pages_site.py` — PASS
  - `make test_ai_repair_protocol test_cogen_verify_oracle test_axiom_kernel test_axiom_audit test_axiom_superopt_pipeline test_workbench_cogen test_mini_rules_e2e test_verify_regression test_fast` — PASS
  - `bash .githooks/pre-commit` — PASS
