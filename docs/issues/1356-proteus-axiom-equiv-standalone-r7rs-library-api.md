---
ID: 1356
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] (proteus axiom equiv) R7RS 汎用スタンドアロンライブラリ化（lib/proteus/axiom/equiv.sld・verify-lir-equiv / optimize-with-oracle 公開 API） (ID: 1356)

## 1. 概要 / Summary
Proteus コンパイラ内部にはすでに `src/axiom/equiv/`（[kernel.scm](../../src/axiom/equiv/kernel.scm), [obs_spec.scm](../../src/axiom/equiv/obs_spec.scm), [symexec.scm](../../src/axiom/equiv/symexec.scm), [normalize.scm](../../src/axiom/equiv/normalize.scm), [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm), [lrat_checker.scm](../../src/axiom/equiv/lrat_checker.scm), [simulation.scm](../../src/axiom/equiv/simulation.scm), [prefilter.scm](../../src/axiom/equiv/prefilter.scm), [patch_apply.scm](../../src/axiom/equiv/patch_apply.scm)）という高機能な等価性検証エンジンが実装されている。

しかし現状、[lib/proteus/axiom/](../../lib/proteus/axiom/proof.sld) には `diff_logic.scm` と `tactics.scm` しか公開されておらず、これらの等価性検証コンポーネントがコンパイラ結合モノリス内部に閉じ込められている。その結果、ユーザープログラム・言語ワークベンチ DSL 作者・REPL・外部 AI エージェントハーネスから `(import (proteus axiom equiv))` として再利用できない。

本 Issue では、`src/axiom/equiv/` の実装を SSOT（コード重複ゼロの `include` 構造）のまま R7RS-small 準拠ライブラリ **`(proteus axiom equiv)`** として公開し、直感的な統合 API（`verify-lir-equiv`, `optimize-with-oracle`, `define-obs-spec`, `define-equiv-certificate`）を提供する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [proof.sld](../../lib/proteus/axiom/proof.sld)
  - [kernel.scm](../../src/axiom/equiv/kernel.scm)
- 関連 Issue:
  - [Issue #1342 ((proteus axiom) R7RS 公開 API 統一・タクティク拡充・標準ライブラリ適用)](./closed/1000-1499/1342-axiom-tactic-and-stdlib-dogfooding-define-total-and-theorems.md)
  - [Issue #1361 (自律 AI スーパーオプティマイザ CLI ＆ optimize-with-oracle 反復ループ)](./1361-axiom-equiv-autonomous-superopt-cli-and-oracle-repair-loop.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `lib/proteus/axiom/equiv.sld`（新規：R7RS `(proteus axiom equiv)` 公開ライブラリ定義）
- [ ] `lib/proteus/axiom/equiv_api.scm`（新規：`verify-lir-equiv` / `optimize-with-oracle` 統合ファサード）
- [ ] [kernel.scm](../../src/axiom/equiv/kernel.scm)
- [ ] [obs_spec.scm](../../src/axiom/equiv/obs_spec.scm)
- [ ] [prefilter.scm](../../src/axiom/equiv/prefilter.scm)
- [ ] `tests/axiom/test_proteus_axiom_equiv_lib.scm`（新規：R7RS ライブラリインポート E2E テスト）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1356-proteus-axiom-equiv-r7rs-library`

> （`polish-issue` フェーズで詳細化予定）

1. `lib/proteus/axiom/equiv.sld` を新設し、TCB カーネルと非 TCB 探索層（`bv_search` / `prefilter`）の責務境界を保ちつつ、コンパイラ内部モジュールとの二重管理を避ける構成で `(proteus axiom equiv)` を公開する。
2. ユーザー向け高水準 API として `(verify-lir-equiv orig opt [obs-spec] [cert])`（結果＋反例入り `(diagnostic ...)` 返却）および `(optimize-with-oracle orig candidate-fn [opts])`（Reference VM Prefilter → 記号実行/LRAT 証明 → 反例返却の 2 段階ループ）を実装する。
3. Proteus インタプリタ・VM・JIT・AOT ELF の全実行モードから `(import (proteus axiom equiv))` が動作することを確認し、R7RS トレーサビリティ台帳へ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `(import (proteus axiom equiv))` がインタプリタ / VM / JIT / AOT ELF で正常にインポート・実行できること
- [ ] `(verify-lir-equiv orig opt)` で正当な最適化が受理され、誤最適化で具体的なレジスタ初期値反例入りの `(diagnostic ...)` S 式が返却されること
- [ ] `*proof-seal-cap*` 等の TCB 内部ケイパビリティが外部ユーザーへ漏洩しないこと（`make verify_kernel_boundary` 0 違反）
- [ ] `make test_r7rs_traceability`、`make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
