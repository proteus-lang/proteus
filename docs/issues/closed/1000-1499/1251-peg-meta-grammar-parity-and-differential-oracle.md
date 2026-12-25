---
ID: 1251
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] peg_meta.peg の現行 parser.scm パリティ確保と全 17 文法差分オラクルテスト追加 (ID: 1251)

## 1. 概要 / Summary
自己生成版メタパーサの本番運用（[1250-peg-self-hosted-production-meta-parser-and-freshness-gate.md](1250-peg-self-hosted-production-meta-parser-and-freshness-gate.md)）において、[peg_meta.peg](../../../../src/peg/grammars/peg_meta.peg) および Direct-Style メタランタイムと、現行手書き CPS [parser.scm](../../../../src/peg/compiler/parser.scm) の文法・意味差分を完全に解消した。
あわせて、リポジトリ内の全 **17** 文法（`src/peg/grammars/*.peg` 15 本 + [rules.peg](../../../../examples/dsl/mini_rules/rules.peg) + [cti_ql.peg](../../../../src/workbench/examples/cti_ql.peg)）を両経路でパースし、最適化後 AST（`ast->sexpr`）の 100% 一致を検証する差分オラクルテスト（Group 5）を追加した。

---

## 2. トレーサビリティ / Traceability
- 関連資料: DSN-25 Phase 2–4, DSN-33-04 §3.2, Issue #894, Issue #907/#908, Issue #948
- 関連 Issue: [1250-peg-self-hosted-production-meta-parser-and-freshness-gate.md](1250-peg-self-hosted-production-meta-parser-and-freshness-gate.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [peg_meta.peg](../../../../src/peg/grammars/peg_meta.peg)（`top_item` / `directive_decl` / `"grammar" ![A-Za-z0-9_]` / `("&&" | "&")` / `rule_def` 簡素化 / 38 ルール）
- [x] [runtime.scm](../../../../src/peg/runtime.scm)（`peg-ds:meta-new-rule-head` の任意 `[type]`・`(memo)` スキップ対応）
- [x] [codegen.scm](../../../../src/peg/compiler/codegen.scm)（CPS `new_rule_head` / `choice_expr` オーバーライド整合）
- [x] [emit_scheme.scm](../../../../src/peg/compiler/emit_scheme.scm)（`%peg-cst-prefix-item->ast` `"&&"` 対応、`%peg-cst-rule->ast` 防御的 `act`、`peg-meta-cst->ast` の `items` 末尾再帰収集）
- [x] [generated_meta_parser.scm](../../../../src/peg/compiler/generated_meta_parser.scm)（再生成: `35,350 B`, SHA-256 `fbbe4e35cbd6700692d3d94bc116d5348ebc173bab566cf2e8ab3477e06ca101`）
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)（`*peg-meta-cc-1*`・`peg-meta-top_item`・`peg-meta-directive_decl` 同期、`peg-meta-header_decl` 置換）
- [x] [test_peg_self_hosting_aot.sh](../../../../tests/peg/test_peg_self_hosting_aot.sh)（`%aot-count-rules` で `items` からルール数集計、`META_AOT_OK 7 38`）
- [x] [test_peg_self_hosting.scm](../../../../tests/peg/test_peg_self_hosting.scm)（Group 5: 全 17 文法差分オラクル + 6 エッジケース + CWE-400 深さ制限テスト追加）

---

## 4. 差分・セキュリティ分析 / Gap & Security Analysis
コード調査で特定された 6 つの文法・意味差分をすべて解消・検証済み:

1. **トップレベル順序と任意 `@directive`**: `grammar_file` を `items=top_item*`（`grammar_decl | directive_decl | rule_def`）へ拡張し、`grammar` 宣言には単語境界 `![A-Za-z0-9_]` を付与して `grammar_file:` 等のルール名との衝突を防止。`peg-meta-cst->ast` は末尾再帰ループ（ローカル `set!` ゼロ）で `AnonymousGrammar`・任意 `@name { ... }`・ルール群を収集。
2. **`new_rule_head` 先読みガード**: `peg-ds:meta-new-rule-head`（[runtime.scm](../../../../src/peg/runtime.scm)）および [codegen.scm](../../../../src/peg/compiler/codegen.scm) を拡張し、行頭で `ident [type]? (memo)? (":" | "=")` を正しく検出。
3. **`&&` 肯定先読み別名**: `pos_pred` を `("&&" | "&")` とし、`%peg-cst-prefix-item->ast` で両方を肯定先読み `PredExpr` へ変換。
4. **`[expr]` と `[a-z]` の曖昧性解消**: #1250 の `%peg-cst-primary->ast` 再パース修正とあわせ、`[a-z]` / `[^0-9]` / `[foo]` / `["a" | "b"]` / `[ws ","]` 等の完全一致を Group 5 で実証。
5. **三重引用符文字列リテラル（`'''...'''` / `"""..."""`）**: `raw_str_dq` / `raw_str_sq` のディスパッチ契約を維持するコメントを明記し、単体パリティ（空文字・内包引用符・エスケープ）を Group 5 で実証。
6. **選択肢先頭の `|` / `/` およびアクション付与位置**: `rule_def` 末尾の冗長な `act=action_block?` を除去し、#1250 の `peg-ds:meta-opt-lead-pipe` 修正と [codegen.scm](../../../../src/peg/compiler/codegen.scm) の `choice_expr` 整合により `parser.scm` と完全一致。

セキュリティ要件:
- CWE-94 識別子バリデーション（`%emit-assert-valid-ident!`）を維持。
- CWE-400 再帰深度上限（`parse-ctx-max-depth`）を Group 5 で直接検証済み。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] 全 17 個の `.peg` ファイルで、CPS `parse-peg-grammar-bootstrap` と Direct-Style 本番 `parse-peg-grammar`（`peg-meta-parse` + `peg-meta-cst->ast`）の最適化後 AST（`ast->sexpr`）が 100% 一致。
- [x] 上記 6 項目のエッジケース単体パリティテストおよび CWE-400 深度制限テストがすべて PASS。
- [x] Stage 1 == Stage 2 バイト完全一致の不動点が維持されている（`make test_peg_self_hosting test_peg_self_hosting_aot` PASS、`META_AOT_OK 7 38 5307`）。
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_peg` が 100% PASS。

---

## 6. 検証結果 / Verification Results (2026-12-26)
- **自己生成メタパーサ不動点**:
  - `src/peg/compiler/generated_meta_parser.scm`: `35,350 B`（38 ルール、`37,557 B` → `-2,207 B`）、SHA-256 `fbbe4e35cbd6700692d3d94bc116d5348ebc173bab566cf2e8ab3477e06ca101`
  - `build/peg_meta_stage1.scm` / `build/peg_meta_stage2.scm`: 3 者すべて SHA-256 完全一致
  - `make generate_peg_meta_parser test_peg_meta_parser_freshness`: PASS（0 diff、CPS/ローカル `set!` 0 件）
- **17 文法差分オラクル & テスト**:
  - `make test_peg`: PASS（`test_peg_self_hosting` Group 5 全 17/17 文法一致 + 6 エッジケース + CWE-400、`test_peg_self_hosting_aot` `META_AOT_OK 7 38 5307`）
  - `make test_c99_peg_grammar test_futamura_projection test_workbench_cogen test_scheme_subset_interp`: PASS（`test_c99_generated_parser_freshness` 0 diff、`test_scheme_subset_interp` 50/50）
  - `make -j4 proteus-cc && ./bin/proteus-cc --version`: PASS
- **静的ゲート・コード生成不変性・不動点**:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability check_scheme_no_diff`: PASS（`lint_sexpr` 671 ファイル、`test_lint_sexpr` 27 件、`check_scheme_no_diff` 0 diff lines vs `167334c`）
  - `./bootstrap.sh`: PASS（全 14 モジュール・`stage2-modular == stage3-modular` SHA-256 `7c725398dcaeec255bcd9f792e794891c5aaa0fbf2c5e0658746096fa00712e2` 完全一致）
  - `bash .githooks/pre-commit`: PASS（3/3 ゲート）
