---
ID: 1342
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] (proteus axiom) R7RS 公開 API 統一・タクティク拡充（induct-nat / bv-decide / omega-lia）および標準ライブラリ実適用ドッグフーディング (ID: 1342)

## 1. 概要 / Summary
現状コードベースの監査により、Axiom の実用展開に関して以下の 2 つの重要なギャップが確認された。

1. **タクティクと R7RS 公開 API の薄さ**: [proof.sld](../../../../lib/proteus/axiom/proof.sld) は `diff_logic` と `tactics` の内部手続きのみを公開しており、ユーザー向けの宣言的サブモジュール構成（`semantics` / `totality` / `refine` / `tactic` / `perceus`）が統一されていない。また [tactics.scm](../../../../lib/proteus/axiom/tactics.scm) の帰納法は `(induct-list var)` のみで、自然数帰納法（`induct-nat`）・場合分け（`cases`）・ビットベクトル自動決定タクティク（`bv-decide`）・複数変数線形整数算術（`omega-lia`）が不足している。
2. **標準ライブラリでのドッグフーディングが 0 件**: 現在 `lib/` 配下（`lib/core/`, `lib/proteus/contrib/`, `src/peg/` 等）で `define/total` や `define-theorem` を実際に使用している箇所が 0 件であり、検証 DSL の表現力・エラーメッセージ品質・コンパイル時間負荷が実戦コードで磨かれていない。

本 Issue では `(proteus axiom)` の公開ライブラリ体系とタクティク群を拡充し、独立したドッグフーディング用ライブラリ [verified_stdlib.scm](../../../../lib/proteus/axiom/verified_stdlib.scm)（既存 `lib/core/` に影響ゼロ、`check_scheme_no_diff` 0 diff 維持）の急所関数群へ実際に `define/total` / `define/verified` / `define-theorem` を適用した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [proof.sld](../../../../lib/proteus/axiom/proof.sld)
  - [tactics.scm](../../../../lib/proteus/axiom/tactics.scm)
  - [diff_logic.scm](../../../../lib/proteus/axiom/diff_logic.scm)
  - [verified_stdlib.scm](../../../../lib/proteus/axiom/verified_stdlib.scm)
  - [proof_verifier.scm](../../../../src/axiom/proof_verifier.scm)
  - [bv_solver.scm](../../../../src/axiom/equiv/bv_solver.scm)
  - [lrat_checker.scm](../../../../src/axiom/equiv/lrat_checker.scm)
  - [DSN-33-46](../../../designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
- 関連 Issue:
  - [Issue #1339 (define/verified 篩型契約 DSL)](./1339-axiom-define-verified-refinement-types-and-hybrid-bce.md)
  - [Issue #1340 (define-semantics 宣言的操作意味論 DSL)](./1340-axiom-define-semantics-declarative-dsl-and-oracle-vc-gen.md)
  - [Issue #1341 (with-reuse FBIP DSL)](./1341-axiom-user-with-reuse-fbip-dsl-and-perceus-contract-bridge.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [proof.sld](../../../../lib/proteus/axiom/proof.sld) — `(proteus axiom)` R7RS 公開 API 統一エクスポート
- [x] [tactics.scm](../../../../lib/proteus/axiom/tactics.scm) — `induct-nat` / `cases` / `omega-lia` / `bv-decide` フック＋フォールバックおよび CWE-400 予算ガード追加
- [x] [verified_stdlib.scm](../../../../lib/proteus/axiom/verified_stdlib.scm)（新規） — `define/total` / `define/verified` / `define-theorem` を 12 関数＋6 定理に実適用（`lib/core/` 無変更により `check_scheme_no_diff` 0 diff）
- [x] [proof_verifier.scm](../../../../src/axiom/proof_verifier.scm) — `proof-register-bv-decide-hook!` による [bv_solver.scm](../../../../src/axiom/equiv/bv_solver.scm) ＋ [lrat_checker.scm](../../../../src/axiom/equiv/lrat_checker.scm) 接続（TCB カーネル非膨張・循環依存回避）
- [x] [module_header.scm](../../../../src/core/module_header.scm) — `compiler_base_proof` 向け新規 `tactics.scm` 公開シンボル 4 件エクスポート追記
- [x] [test_proof_dsl.scm](../../../../tests/axiom/test_proof_dsl.scm) — 既存回帰互換確認（28/28 PASS）
- [x] [test_axiom_tactics_and_dogfood.scm](../../../../tests/axiom/test_axiom_tactics_and_dogfood.scm)（新規） — 新規タクティク正常系・反例負系・CWE-400 予算超過・ドッグフーディング `--proof-stats` 検証（29/29 PASS）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) — `test_axiom_tactics_and_dogfood` ターゲットおよび `LINT_SEXPR` 対象追加

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1342-axiom-tactics-and-stdlib-dogfooding`

### 4.1 セキュリティ・堅牢性設計（CWE-400 / Fail-Closed / TCB 境界）
- **リソース枯渇防御 (CWE-400)**:
  - 全タクティクで `*proof-max-tactic-steps*` を `proof-tactic-tick!` で消費し、上限超過時は `'budget-exceeded` を返して Fail-Closed に拒否。
  - `omega-lia` の Fourier-Motzkin 消去に `*proof-lia-max-vars*` (`16`)・`*proof-lia-max-constraints*` (`64`) の上限を設け、制約爆発および整数オーバーフローを `proof-safe-int?` / GCD 正規化で遮断。
  - `bv-decide` に `*proof-bv-max-vars*` (`8`) の上限を設け、超過時・反例発見時・未証明時はすべて Fail-Closed で `'failed` / `'budget-exceeded` を返却。
- **TCB カーネル非膨張・循環依存回避**:
  - `lib/proteus/axiom/tactics.scm` は純粋 R7RS ライブラリとして `src/axiom/equiv/bv_solver.scm` を直接参照せず、`proof-register-bv-decide-hook!` 経由で外部接続（未登録時は純粋ブール恒真性のみ判定する健全な Fail-Closed フォールバック）。
  - 既存 `kernel.scm` や `*proof-seal-cap*` 検証契約は一切変更せず、`make verify_kernel_boundary` 不変。

### 4.2 完了内容
1. `lib/proteus/axiom/tactics.scm` に `*proof-lia-max-vars*`、`*proof-lia-max-constraints*`、`*proof-bv-max-vars*`、`proof-register-bv-decide-hook!`、`(induct-nat var)`、`(cases pred)`、有界 Fourier-Motzkin `omega-lia`、`bv-decide` を実装。
2. `src/axiom/proof_verifier.scm` に `%proof-bv-normalize-expr` / `%proof-bv-normalize-pred` / `%proof-bv-decide-via-solver` を実装し、`axiom-bv-check-formula`（LRAT 検証付き `bv_solver.scm`）を自動登録。
3. `lib/proteus/axiom/proof.sld` および `src/core/module_header.scm` のエクスポートを統一。
4. `lib/proteus/axiom/verified_stdlib.scm` を新設し、12 関数（`define/total` 10 件＋`define/verified` 2 件）および 6 定理（`unfold` / `split-if` / `induct-nat` / `omega-lia` / `bv-decide`）を実適用。
5. `tests/axiom/test_axiom_tactics_and_dogfood.scm` を追加し、`mk/test_compiler.mk` へ配線。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `make test_axiom_tactics_and_dogfood`: **29/29 PASS**（`induct-nat` / `cases` / `omega-lia` / `bv-decide` 正常系・反例負系・CWE-400 `'budget-exceeded` Fail-Closed）
- [x] `lib/proteus/axiom/verified_stdlib.scm` で 12 関数＋6 定理を実適用し、`proof-stats-summary` で `total-proved=15`、`theorem-proved=6`、`theorem-erased=6`、`scheme-bce=3`、`pco-bce=3`、`fuel-elided=33`、`pco-fuel=5`、`hybrid-fallback=0`、CTFE 評価値 `252`、およびホスト実行値一致を確認
- [x] `make test_proof_dsl`: **28/28 PASS**
- [x] `make test_r7rs_traceability`（202 `.sld` / 86 `.scm` 100% PASS）および `make verify_kernel_boundary`（`nm` ゼロ埋め込み・カーネル境界 0 違反）PASS
- [x] `SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff across 2 Scheme suites）および `make test_verify_regression`（**73/73 PASS**）PASS
- [x] `./bootstrap.sh && make -j4 jit cng vm && make sync_public_claims`（Stage 0a Self-SAST 0 violations、Stage 0b PASS、Stage 0c **83/83 PASS**、全 18 モジュール＋最終 ELF `stage2-modular == stage3-modular` SHA-256: `8cc0458029b5b94c2bb64703e901b33f6bcf6cbfb168adc9a14d347892e1254c`、`15,815,480 B`）および `bash .githooks/pre-commit` PASS

---

## 6. 完了記録 / Verification Results (2027-01-01)
- `make test_axiom_tactics_and_dogfood`: **29/29 PASS**
- `make test_proof_dsl`: **28/28 PASS**
- `make lint_sexpr`: **804 file(s) balanced, PASS**
- `make verify_kernel_boundary`: **PASS**（`bin/proteus=0`, `bin/proteus-vm=0`, 0 upward refs）
- `make test_r7rs_traceability`: **100% PASS**（202 `.sld`, 86 `.scm`）
- `./bootstrap.sh`: **PASS**（`bin/proteus-boot` SHA-256: `8cc0458029b5b94c2bb64703e901b33f6bcf6cbfb168adc9a14d347892e1254c`）
- `bash .githooks/pre-commit`: **PASS**
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: 0 diff）
- `make test_verify_regression`: **73/73 PASS**
