---
ID: 1253
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] Direct-Style PEG 生成パーサのエラー診断強化（行・列・期待トークン） (ID: 1253)

## 1. 概要 / Summary
Direct-Style 生成パーサ（[emit_scheme.scm](../../../../src/peg/compiler/emit_scheme.scm) / [runtime.scm](../../../../src/peg/runtime.scm)）で構文エラーが発生した際、正常系の高速パスに余計なオーバーヘッドを与えず、`line:col`・期待トークン一覧・アクティブなルール名スタック・境界制限付きソース抜粋（キャレット `^` 付き）を返す診断 API（`peg-ds:parse-result` / `peg-ds:format-error` / `<prefix>parse-result`）を整備した。
あわせて先読み（`!e`/`&e`）による `expected` 汚染の抑止、全 5 メタスキャナの失敗ラベル補完、および CWE-400 / CWE-117 対策を実装した。

---

## 2. トレーサビリティ / Traceability
- 関連資料: DSN-33-04 §3.2, Issue #948, [1250-peg-self-hosted-production-meta-parser-and-freshness-gate.md](1250-peg-self-hosted-production-meta-parser-and-freshness-gate.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [runtime.scm](../../../../src/peg/runtime.scm)（`<parse-context>` 4 フィールド追加、`parse-ctx-update-max-pos!` 抑止＆上限 16、全 5 メタスキャナ期待ラベル、`peg-ds:rule-memo`/`peg-ds:rule-lr` オプトイン追跡、`%peg-ds-sanitize-char`/`%peg-ds-sanitize-string`/`%peg-ds-extract-line-excerpt`/`peg-ds:parse-result`/`peg-ds:format-error`）
- [x] [emit_scheme.scm](../../../../src/peg/compiler/emit_scheme.scm)（`peg-pred-expr?` 先読み抑制、`%emit-peg-grammar->scheme` `<prefix>parse-result` 出力）
- [x] [generated_meta_parser.scm](../../../../src/peg/compiler/generated_meta_parser.scm)（再生成: `35,821 B`, SHA-256 `393c8a1f042bc23eaadff6d1fa70008749ca7cc5593c24a178017c7a47742a71`）
- [x] [generated_c99_parser.scm](../../../../src/frontends/c99/generated_c99_parser.scm)（再生成: `c99ds-parse-result` 追加・先読み抑制反映）
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)（新規ランタイム・生成シンボル 22 件公開）
- [x] [test_peg_runtime.scm](../../../../tests/peg/test_peg_runtime.scm)（Group 5: 抑制・上限 16・全 5 メタスキャナ・160 文字切り詰め・CWE-117 サニタイズ）
- [x] [test_peg_emit_scheme.scm](../../../../tests/peg/test_peg_emit_scheme.scm)（Group 6: 先読み非汚染・複数行 `2:8`・ルールスタック・EOF・`end of input` / 後続候補・長行＆ESC サニタイズ・`peg-meta-parse-result`・後方互換）

---

## 4. 現状課題と設計・セキュリティ要件 / Gap & Security Analysis
### 解消済み 4 課題
1. **先読みによる `expected` 汚染**: `peg-pred-expr?` 評価前後で `parse-ctx-suppress-err?` を退避・`#t` 設定・復元し、`!e`/`&e` 内の失敗記録を完全に抑止。
2. **メタスキャナの期待ラベル欠落**: `peg-ds:meta-ident`（`"identifier"`）・`peg-ds:meta-string-lit`（`"string literal"`）・`peg-ds:meta-regex-lit`（`"regex literal"`）・`peg-ds:meta-char-class`（`"char class"`）・`peg-ds:meta-action-block`（`"action block"`）の全失敗経路にラベル記録を追加。
3. **構造化エラー返却 API 不在**: `peg-ds:parse-result`（成功 `(ok val end-pos)` / 失敗 `(err line col pos expected rule-stack snippet)`）および全生成パーサの `<prefix>parse-result` を追加。
4. **ソース抜粋・ルール文脈の欠落**: 失敗時（Pass 2）のみ `track-rules? = #t` で再パースし、ルールスタックとキャレット `^` 付きサニタイズ抜粋を生成（正常系高速パスはゼロオーバーヘッド）。

### セキュリティ対策
- **CWE-400 対策**: `*peg-max-expected*`（`16`）および `*peg-max-excerpt-len*`（`160`）で上限を強制。
- **CWE-117 対策**: `%peg-ds-sanitize-char` / `%peg-ds-sanitize-string` で制御文字（ESC・BEL・NUL・CR・LF 等）を `?` に置換（タブは空白化）。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `!e` / `&e` 先読み失敗が `parse-ctx-expected` を汚染しない。
- [x] `<prefix>parse-result` および `peg-ds:format-error` が正確な `line:col`・期待トークン・ルール名・`<= 160` 文字の抜粋キャレットを返す。
- [x] 既存 `peg-ds:parse`（`PEGSyntaxError`）および `peg-ds:parse-partial` の後方互換性が 100% 維持される。
- [x] `make test_c99_peg_grammar` が鮮度一致・回帰なしで PASS。
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_peg` が 100% PASS。

---

## 6. 検証結果 / Verification Results (2026-12-26)
- **自己生成パーサ再生成・鮮度・不動点**:
  - `src/peg/compiler/generated_meta_parser.scm`: `35,821 B`, SHA-256 `393c8a1f042bc23eaadff6d1fa70008749ca7cc5593c24a178017c7a47742a71`（`peg_meta_stage1.scm` / `peg_meta_stage2.scm` と 3 者完全一致）
  - `make test_peg_meta_parser_freshness test_c99_generated_parser_freshness`: PASS（0 diff）
- **診断 & 回帰テスト**:
  - `make test_peg`: PASS（`test_peg_runtime` Group 5、`test_peg_emit_scheme` Group 6、`test_peg_self_hosting` 17/17、`test_peg_self_hosting_aot` `META_AOT_OK 7 38 2500`）
  - `make test_c99_peg_grammar test_futamura_projection test_workbench_cogen test_scheme_subset_interp`: PASS（`test_scheme_subset_interp` 50/50）
  - `make -j4 proteus-cc && ./bin/proteus-cc --version`: PASS（`proteus-cc (Proteus C99/GNU GCC compatible) 13.0.0`）
- **静的ゲート・コード生成不変性・不動点**:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability check_scheme_no_diff`: PASS（`lint_sexpr` 671 ファイル、`test_lint_sexpr` 27 件、`check_scheme_no_diff` 0 diff lines vs `e72fc0b`）
  - `./bootstrap.sh`: PASS（全 14 モジュール・`stage2-modular == stage3-modular` SHA-256 `7c725398dcaeec255bcd9f792e794891c5aaa0fbf2c5e0658746096fa00712e2` 完全一致）
  - `bash .githooks/pre-commit`: PASS（3/3 ゲート）
