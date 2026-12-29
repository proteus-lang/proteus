---
ID: 1339
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Axiom 篩型契約 DSL (define/verified) ＆ ハイブリッド検証（静的 BCE 封印＋未証明部の自動実行時契約フォールバック） (ID: 1339)

## 1. 概要 / Summary
現行の Axiom（[proof_verifier.scm](../../src/axiom/proof_verifier.scm) / [Issue #994](./closed/0500-0999/994-implement-proteus-proof-dsl-totality-theorems-and-bce.md)）では、停止性検証（`define/total`）および定理検証（`define-theorem`）は実装されているものの、関数の引数・戻り値に篩型（Refinement Types、例：`0 <= idx < (vector-length v)`）を直接記述する **`(define/verified ...)`** ユーザー DSL が未実装である。

本 Issue では、以下を一体で提供するハイブリッド検証 DSL `(define/verified ...)` を構築する。
1. **篩型シグネチャ解析**: 引数・戻り値の事前/事後条件（差分制約・線形不等式・型述語）を宣言的に記述可能にする。
2. **内蔵ソルバによる静的証明＆BCE 封印**: [diff_logic.scm](../../lib/proteus/axiom/diff_logic.scm) および [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm) で静的に証明できた配列・ベクタ・バイトベクタ参照箇所にのみ `*proof-seal-cap*` 認証済み `:bounds-checked` シールを付与し、Pass 090 / 132c で境界チェックを安全に消去する（[Issue #1311](./closed/1000-1499/1311-pco-auto-seal-contract-emission-e2e-pipeline.md) 連携）。
3. **未証明部の自動実行時契約フォールバック**: 静的に閉じなかった事前条件や境界アクセスのみを自動的に実行時契約チェック（`define/c` 相当の軽量ガード）へ残し、「全か無か」にならず段階的に検証カバレッジを広げられるようにする（strict モードでは未証明をコンパイルエラー化可能）。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-11 多言語フロントエンド ＆ CTFE アーキテクチャ](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #994 (Proteus Proof DSL: totality, theorems & BCE)](./closed/0500-0999/994-implement-proteus-proof-dsl-totality-theorems-and-bce.md)
  - [Issue #1311 (PCO 自動発行↔消費 E2E パイプライン)](./closed/1000-1499/1311-pco-auto-seal-contract-emission-e2e-pipeline.md)
- 関連 Issue:
  - [Issue #1342 ((proteus axiom) R7RS 公開 API 統一・タクティク拡充・標準ライブラリ適用)](./1342-axiom-tactic-and-stdlib-dogfooding-define-total-and-theorems.md)
  - [Issue #1348 (Axiom 信頼境界仕様・段階的検証レベル CLI)](./1348-axiom-trust-boundary-specification-staged-adoption-and-interactive-diagnostics.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [proof_verifier.scm](../../src/axiom/proof_verifier.scm)
- [ ] [diff_logic.scm](../../lib/proteus/axiom/diff_logic.scm)
- [ ] [proof.sld](../../lib/proteus/axiom/proof.sld)
- [ ] [015_dsl_expander.scm](../../src/frontends/scheme/015_dsl_expander.scm)
- [ ] [090_rtyper.scm](../../src/frontends/scheme/090_rtyper.scm)
- [ ] [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)
- [ ] `tests/axiom/test_define_verified_refinement.scm`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1339-axiom-define-verified-refinement-types`

> （`polish-issue` フェーズで詳細化予定）

1. `(define/verified (fn (x pred-or-refinement) ...) [:requires ...] [:ensures ...] [:mode hybrid|strict] body ...)` の構文展開器と検証条件（VC）生成器を [015_dsl_expander.scm](../../src/frontends/scheme/015_dsl_expander.scm) および [proof_verifier.scm](../../src/axiom/proof_verifier.scm) に実装する。
2. 証明に成功した添字式のみ `*proof-seal-cap*` で `:bounds-checked` 封印し、未証明の添字や公開境界の事前条件には実行時契約チェックを自動挿入する（ハイブリッド降格統計を `*proof-stats*` に記録）。
3. 偽造属性（`PROOF-CWE-807`）・境界外アクセス負例・strict モード拒否・ハイブリッドモードでの BCE 消去＋実行時保護の E2E テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `(define/verified ...)` で静的証明済み添字の境界チェックが PCO 経由で消去され、`--proof-stats` に `pco-bce` として計上されること
- [ ] 静的証明不可のパスがハイブリッドモードで安全に実行時契約へ降格し、境界外入力を確実に捕捉すること（strict モードではコンパイルエラー＋反例診断）
- [ ] 偽造 `:bounds-checked` 混入が `PROOF-CWE-807` で Fail-Closed 拒否されること
- [ ] `make verify_kernel_boundary`、`make check_scheme_no_diff`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
