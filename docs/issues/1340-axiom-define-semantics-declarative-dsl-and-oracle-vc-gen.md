---
ID: 1340
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Axiom 宣言的操作意味論 DSL (define-semantics ...) による参照インタプリタ・記号実行器・VC 生成器の SSOT 自動導出 (ID: 1340)

## 1. 概要 / Summary
現在の Proteus では、LIR / 中間言語の意味論が以下の複数箇所に手書きで分散している。
- 実行可能意味論・参照 VM（[lir_interpreter.scm](../../src/vm/lir_interpreter.scm)）
- 記号実行ステップ（[symexec.scm](../../src/axiom/equiv/symexec.scm)）
- ピープホール網羅等価検証（[peephole_exhaustive_verifier.scm](../../src/core/verify/peephole_exhaustive_verifier.scm)）

この三重管理は、新命令（例：O4 のベクトル命令や C11 アトミック・TLS 命令）を追加するたびに「VM と記号実行の意味論ドリフト」や検証漏れを生む構造的リスクとなっている。

本 Issue では、`define-language` の横に操作意味論（評価・遷移規則）を宣言する **`(define-semantics ...)`** DSL を実装し、単一の意味論定義（SSOT）から以下を自動導出できるようにする。
1. **参照インタプリタ（オラクル）**（Differential Fuzzing / Prefilter 用）
2. **記号実行遷移関数および検証条件（VC）生成器**（[symexec.scm](../../src/axiom/equiv/symexec.scm) / [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm) 入力用）
3. **意味論整合性チェック**（`define-language` の全コンストラクタに対する網羅性検証）

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-22 言語ワークベンチ・インタプリタ生成アーキテクチャ](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 関連 Issue:
  - [Issue #1343 (bv_solver / symexec の除算・SIMD・多幅拡張)](./1343-axiom-bv-solver-div-rem-simd-fp-and-incremental-lrat.md)
  - [Issue #1346 (Axiom PCO の O4/O5・Superopt 全面接続)](./1346-axiom-pco-compiler-pass-integration-for-o4-o5-and-codegen.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/axiom/semantics_dsl.scm`（新規：`define-semantics` 構文解析・オラクル／記号実行／VC コード生成器）
- [ ] [015_dsl_expander.scm](../../src/frontends/scheme/015_dsl_expander.scm)
- [ ] [symexec.scm](../../src/axiom/equiv/symexec.scm)
- [ ] [lir_interpreter.scm](../../src/vm/lir_interpreter.scm)
- [ ] [peephole_exhaustive_verifier.scm](../../src/core/verify/peephole_exhaustive_verifier.scm)
- [ ] `tests/axiom/test_define_semantics_ssot.scm`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1340-axiom-define-semantics-ssot`

> （`polish-issue` フェーズで詳細化予定）

1. `(define-semantics <sem-name> #:for <lang-name> (state ...) (rule (<op> args ...) => ...) ...)` の構文と静的網羅性チェッカを実装する。
2. 同一の `define-semantics` 定義から、具体評価器（オラクル）と記号実行遷移（`sym-add` / `sym-load` / 状態更新式）の双方をマクロ展開で生成する。
3. まずコア算術・ビット演算・メモリオペコード群のパイロット定義を移行し、導出オラクルと既存 `<lir-vm>`・`symexec.scm` の 100% 一致を差分テストで実証する（TCB 境界不変を維持）。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `(define-semantics ...)` から参照オラクルと記号実行遷移・VC 生成器が単一ソースから導出され、具体実行と記号実行の一致（Soundness テスト）が PASS すること
- [ ] `define-language` 側の未定義・欠落オペコードに対する網羅性検証がコンパイル時に機能すること
- [ ] 導出記号実行器が TCB カーネル境界（`make verify_kernel_boundary`）を一切侵さないこと
- [ ] `make lint_sexpr`、`make check_scheme_no_diff`、`./bootstrap.sh` がすべて PASS すること
