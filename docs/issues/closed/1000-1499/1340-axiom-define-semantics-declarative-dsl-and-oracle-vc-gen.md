---
ID: 1340
種別: Feature
優先度: P1 (High)
カテゴリ: Axiom / Semantics / DSL
ステータス: Closed
完了日: 2027-01-01
---

# [FEAT/ENH] Axiom 宣言的操作意味論 DSL (define-semantics ...) による参照インタプリタ・記号実行器・VC 生成器の SSOT 自動導出 (ID: 1340)

## 1. 概要 / Summary
`define-language` の横に操作意味論（評価・遷移規則）を宣言する **`(define-semantics ...)`** DSL を実装し、単一の意味論定義（SSOT）から以下を自動導出・検証可能にした：
1. **具体参照評価器（オラクル）**（`<sem>-eval-op`：64-bit モジュラ算術・ビット演算・比較・メモリ遷移）
2. **記号実行遷移・VC 生成器**（`<sem>-sym-step`：[symexec.scm](../../../../src/axiom/equiv/symexec.scm) / [bv_solver.scm](../../../../src/axiom/equiv/bv_solver.scm) 互換の `sym-*` 項）
3. **静的網羅性チェッカ**（欠落・重複・未知オペコードを `:exhaustive #t` 時に `SEM-EXHAUSTIVE-001` で Fail-Closed 拒否）

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-22 言語ワークベンチ・インタプリタ生成アーキテクチャ](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [semantics_dsl.scm](../../../../src/axiom/semantics_dsl.scm)
  - [015_dsl_expander.scm](../../../../src/frontends/scheme/015_dsl_expander.scm)
  - [lir_semantics.scm](../../../../src/lir/lir_semantics.scm)
  - [symexec.scm](../../../../src/axiom/equiv/symexec.scm)
  - [test_define_semantics_ssot.scm](../../../../tests/axiom/test_define_semantics_ssot.scm)
- 関連 Issue:
  - [Issue #1343 (bv_solver / symexec の除算・SIMD・多幅拡張)](../../1343-axiom-bv-solver-div-rem-simd-fp-and-incremental-lrat.md)
  - [Issue #1346 (Axiom PCO の O4/O5・Superopt 全面接続)](../../1346-axiom-pco-compiler-pass-integration-for-o4-o5-and-codegen.md)

---

## 3. 実装内容 / Implementation Summary
- **Branch**: `feat/1340-axiom-define-semantics-ssot`
- **[semantics_dsl.scm](../../../../src/axiom/semantics_dsl.scm)**（新規・Axiom TCB カーネル外・Wasm ブラウザ予算 `+0 B`・CWE-400 `*sem-max-depth* = 256`）:
  - `semantics-parse-define-semantics`（純粋 R7RS 互換 `:for` / `:exhaustive` / `:opcodes` キーワード解析、`SEM-MALFORMED-001`）
  - `semantics-check-exhaustiveness`（欠落・重複・未知オペコード検出、`SEM-EXHAUSTIVE-001` Fail-Closed）
  - `semantics-expand-define-semantics`（`<sem>-rules`, `<sem>-opcodes`, `<sem>-eval-op`, `<sem>-sym-step` を単一正本から導出）
  - `semantics-concretize-sym-expr`（記号項→具体評価器 Soundness 検査用、深度超過時は `(err SEM-DEPTH-LIMIT)`）
  - パイロット 12 コアオペコード定義（`add`, `sub`, `mul`, `and`, `or`, `xor`, `shl`, `shr`, `eq`, `lt`, `load`, `store`）
- **[015_dsl_expander.scm](../../../../src/frontends/scheme/015_dsl_expander.scm)**: `define-semantics` 展開ディスパッチ追加
- **[mk/sources.mk](../../../../mk/sources.mk)**・**[scripts/build_manifest.sexp](../../../../scripts/build_manifest.sexp)**（ドリフト 0 件）・**[module_header.scm](../../../../src/core/module_header.scm)**・**[mk/test_compiler.mk](../../../../mk/test_compiler.mk)**（`test_define_semantics_ssot`）
- **[test_define_semantics_ssot.scm](../../../../tests/axiom/test_define_semantics_ssot.scm)**（新規 5 グループ単体テスト）

---

## 4. 検証結果 / Verification Results
- `make test_define_semantics_ssot`: **67/67 PASS**
  - Test 1: パイロット 12 オペコード（算術・ビット・比較・`load`/`store`）の Soundness（`concretize(sym-step) == eval-op`）
  - Test 2: `expand-dsl-forms` 経由の新規 `define-semantics` 二正面導出＋Soundness
  - Test 3: 網羅性検証（欠落・重複で `SEM-EXHAUSTIVE-001` Fail-Closed、未知オペコード検出）
  - Test 4: `lir_semantics.scm` / `symexec.scm` 規約パリティ
  - Test 5: 深度 300 記号木に対する CWE-400 `(err SEM-DEPTH-LIMIT)` 防御
- `make test_proof_dsl`: **28/28 PASS**
- `./build/proteus-build check-manifest`: **0 drift**
- フル 3 段階 `./bootstrap.sh` + `make -j4 jit cng vm`: **PASS**
  - Stage 0a Self-SAST: `0 violation(s)`
  - Stage 0b Proof Contracts & 0-Byte Erasure: PASS
  - Stage 0c Self-DAST & 4-Way Oracle: **83/83 PASS**
  - 全 18 モジュール + `proteus_kernel_stdlib` + 最終 ELF 不動点 `stage2-modular == stage3-modular`（`bin/proteus-boot` SHA-256: `110ef63fe63c7c37053129acc1d7ee1bffeacb047e529569a85edd5fb1cc94e4`, `15,742,912 B`）
- `make verify_kernel_boundary`: **PASS**（0 Layer 1 symbols、`nm zero-embed: bin/proteus=0, bin/proteus-vm=0`、0 upward refs）
- `make sync_public_claims` + `bash .githooks/pre-commit`: **PASS**（`lint_sexpr` 800 ファイル 29/29、ゼロ Gauche、`verify_module_headers` 17/17、R7RS トレーサビリティ、`test_lint_dockerfile` 11/11、Wasm stub 署名一致、Public claims PASS、Markdown link audit 117 ファイル 0 エラー、Pages static PASS）
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: 0 diff lines across 2 Scheme suites）
- `make test_verify_regression`: **73/73 assertions PASS**

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `(define-semantics ...)` から参照オラクルと記号実行遷移・VC 生成器が単一ソースから導出され、具体実行と記号実行の一致（Soundness テスト）が全パイロット 12 命令で PASS する
- [x] 対象言語側の未定義・欠落・重複オペコードに対する網羅性検証（`:exhaustive #t`）がコンパイル時に Fail-Closed で機能する
- [x] 既存 `lir_semantics.scm` および `symexec.scm` 規約とのパリティテストが PASS する
- [x] 導出記号実行器が TCB カーネル境界（`make verify_kernel_boundary`）を一切侵さない
- [x] `bash .githooks/pre-commit`（`verify_zero_gauche`・`lint_sexpr` 含む）、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、`./bootstrap.sh`（3 段階不動点 `stage2 == stage3`）、`make -j4 jit cng vm` がすべて PASS する
