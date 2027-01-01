---
ID: 1342
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] (proteus axiom) R7RS 公開 API 統一・タクティク拡充（induct-nat / bv-decide / omega-lia）および標準ライブラリ実適用ドッグフーディング (ID: 1342)

## 1. 概要 / Summary
現状コードベースの監査により、Axiom の実用展開に関して以下の 2 つの重要なギャップが確認された。

1. **タクティクと R7RS 公開 API の薄さ**: [proof.sld](../../lib/proteus/axiom/proof.sld) は `diff_logic` と `tactics` の内部手続きのみを公開しており、ユーザー向けの宣言的サブモジュール構成（`semantics` / `totality` / `refine` / `tactic` / `perceus`）が統一されていない。また [tactics.scm](../../lib/proteus/axiom/tactics.scm) の帰納法は `(induct-list var)` のみで、自然数帰納法（`induct-nat`）・強帰納法・ビットベクトル自動決定タクティク（`bv-decide`）・線形整数算術（`omega-lia`）が不足している。
2. **標準ライブラリでのドッグフーディングが 0 件**: 現在 `lib/` 配下（`lib/core/`, `lib/proteus/contrib/`, `src/peg/` 等）で `define/total` や `define-theorem` を実際に使用している箇所が 0 件であり、検証 DSL の表現力・エラーメッセージ品質・コンパイル時間負荷が実戦コードで磨かれていない。

本 Issue では `(proteus axiom)` の公開ライブラリ体系とタクティク群を拡充し、標準ライブラリの急所（算術・バイト列走査・暗号/圧縮・PEG ヘルパー等）へ実際に適用してドッグフーディングを行う。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [proof.sld](../../lib/proteus/axiom/proof.sld)
  - [tactics.scm](../../lib/proteus/axiom/tactics.scm)
  - [diff_logic.scm](../../lib/proteus/axiom/diff_logic.scm)
  - [proof_verifier.scm](../../src/axiom/proof_verifier.scm)
- 関連 Issue:
  - [Issue #1339 (define/verified 篩型契約 DSL)](./closed/1000-1499/1339-axiom-define-verified-refinement-types-and-hybrid-bce.md)
  - [Issue #1340 (define-semantics 宣言的操作意味論 DSL)](./closed/1000-1499/1340-axiom-define-semantics-declarative-dsl-and-oracle-vc-gen.md)
  - [Issue #1341 (with-reuse FBIP DSL)](./closed/1000-1499/1341-axiom-user-with-reuse-fbip-dsl-and-perceus-contract-bridge.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [proof.sld](../../lib/proteus/axiom/proof.sld)
- [ ] [tactics.scm](../../lib/proteus/axiom/tactics.scm)
- [ ] [diff_logic.scm](../../lib/proteus/axiom/diff_logic.scm)
- [ ] [proof_verifier.scm](../../src/axiom/proof_verifier.scm)
- [ ] `lib/proteus/axiom/`（必要に応じてサブライブラリ `.sld` 追加）
- [ ] `tests/axiom/test_proof_dsl.scm`（拡充）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1342-axiom-tactics-and-stdlib-dogfooding`

> （`polish-issue` フェーズで詳細化予定）

1. [tactics.scm](../../lib/proteus/axiom/tactics.scm) に `(induct-nat var)`、`cases`、`bv-decide`（[bv_solver.scm](../../src/axiom/equiv/bv_solver.scm) への LRAT 検証付き委譲）、および複数変数線形不等式に対応する `omega-lia` を追加し、すべて `*proof-max-tactic-steps*` で CWE-400 上限管理する。
2. `(proteus axiom)` のエクスポートを整備し、R7RS ライブラリとして一貫した命名・ドキュメントを提供する。
3. `lib/` および `src/` の急所（例：整数/ビット演算ユーティリティ・配列探索・コーデック境界ループ・CTFE 対象関数）最低 10 関数へ `define/total` / `define-theorem` を実適用し、Fuel 免除・BCE・0 バイト消去の効果を `--proof-stats` で実測する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 新規タクティク（`induct-nat` / `cases` / `bv-decide` / `omega-lia`）の正常系・反例負例・ステップ予算超過（CWE-400）テストが 100% PASS すること
- [ ] 標準ライブラリ・実用モジュール 10 関数以上で `define/total` / `define-theorem` が実稼働し、0 バイト消去および Fuel 免除・BCE が確認できること
- [ ] `make test_r7rs_traceability`、`make verify_kernel_boundary`、`make check_scheme_no_diff`、`./bootstrap.sh` がすべて PASS すること
