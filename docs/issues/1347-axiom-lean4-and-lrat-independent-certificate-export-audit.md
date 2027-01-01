---
ID: 1347
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Axiom 外部独立監査向け Proof Certificate 輸出（スタンドアロン LRAT ＆ オプション Lean 4 スケルトン）＋ TCB サイズ・依存ラチェットゲート (ID: 1347)

## 1. 概要 / Summary
Axiom の極小 TCB カーネルは [lrat_checker.scm](../../src/axiom/equiv/lrat_checker.scm)（367 行）と `verify_kernel_boundary` により内部的に高い独立性を保っているが、以下の 2 点が長期的な信頼性保証（特に外部第三者監査）に向けて未整備である。

1. **外部独立チェッカ向け証明書の輸出経路がない**: 現状 LRAT 証明はインメモリで検証・破棄されており、外部の独立検証器（`cake_lpr` / `lrat-check` 等の標準 DIMACS+LRAT チェッカ、および希望する重要定理に対する Lean 4 `.lean` 定理・証明スケルトン）で第三者が再検証できるファイル出力（`--emit-lrat-cert` / `--emit-lean4-stub`）がない。
2. **TCB 肥大化を防ぐ自動ラチェットがない**: `src/axiom/equiv/` 全体は現在約 5,300 行（うち純粋 TCB カーネル群 `kernel.scm`, `obs_spec.scm`, `lrat_checker.scm`, `normalize.scm`, `symexec.scm`, `simulation.scm`, `security_check.scm` 等）に達しており、今後の機能追加で誤って非信頼コード（CLI / 統計 / 探索器 / I/O）や過剰なコード量が TCB へ混入するのを継続監視する「TCB 行数上限＆依存グラフ監査ラチェット」が必要である。

本 Issue では、スタンドアロン証明書エクスポートと CI 常設の TCB サイズ・依存監査ゲートを構築する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1038 (TCB Kernel 分離 ＆ define-obs-spec)](./closed/1000-1499/1038-split-proof-verifier-tcb-kernel-and-add-define-obs-spec.md)
  - [Issue #1058 (Minimal LRAT Checker 分離)](./closed/1000-1499/1058-split-bv-solver-into-untrusted-search-and-minimal-lrat-checker.md)
  - [Issue #1059 (4-Stage Proof Audit & Vacuous Precondition Checks)](./closed/1000-1499/1059-implement-4-stage-proof-audit-and-vacuous-precondition-checks.md)
- 関連 Issue:
  - [Issue #1328 (Proof-Carrying ABI マニフェスト)](./closed/1000-1499/1328-proof-carrying-abi-attestation-manifest-export.md)
  - [Issue #1348 (Axiom 信頼境界仕様・段階的検証レベル CLI)](./closed/1000-1499/1348-axiom-trust-boundary-specification-staged-adoption-and-interactive-diagnostics.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lrat_checker.scm](../../src/axiom/equiv/lrat_checker.scm)
- [ ] [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm)
- [ ] [audit.scm](../../src/axiom/equiv/audit.scm)
- [ ] [kernel.scm](../../src/axiom/equiv/kernel.scm)
- [ ] `src/axiom/cert_export.scm`（新規：非 TCB の DIMACS/LRAT・Lean 4 スケルトン出力器）
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [ci.yml](../../.github/workflows/ci.yml)
- [ ] `tests/axiom/test_cert_export_and_tcb_ratchet.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1347-axiom-cert-export-and-tcb-ratchet`

> （`polish-issue` フェーズで詳細化予定）

1. 非 TCB 側（`src/axiom/cert_export.scm`）に、標準 DIMACS CNF（`.cnf`）＋標準テキスト LRAT（`.lrat`）の決定論的シリアライザと、任意で `define-theorem` / `equiv-proof` の定理文を Lean 4 構文（`BitVec 64` 等）へ写像するオプションエクスポータを実装する（TCB 側への依存追加ゼロ）。
2. `verify_kernel_boundary` を拡張し、TCB モジュールごとの「許可インポート表」「禁止シンボル検査（CLI / I/O / 探索器 / `eval`）」「TCB 総行数上限ラチェット」を自動検証して CI へ常設化する。
3. 出力した `.cnf` + `.lrat` を自前 [lrat_checker.scm](../../src/axiom/equiv/lrat_checker.scm) のスタンドアロン再生（および外部チェッカ利用可能環境での交差検証）で検証するテストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `--emit-lrat-cert` で標準 DIMACS `.cnf` + `.lrat` が決定論的に出力され、独立再読み込み検証で PASS し、1 行改ざん時に FAIL すること
- [ ] `--emit-lean4-stub` で `define-theorem` / `equiv-proof` の正当な Lean 4 定理スケルトンが出力されること（ビルド時の Lean 4 依存は完全ゼロを維持）
- [ ] TCB 行数・依存ラチェットゲートが CI で常時稼働し、意図的な非 TCB シンボル混入を即座に検出すること
- [ ] `make verify_kernel_boundary`、`make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
