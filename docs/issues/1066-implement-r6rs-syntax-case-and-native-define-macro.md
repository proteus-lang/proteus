---
ID: 1066
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] R6RS syntax-case / 手続き的マクロ基盤の実装 ＆ 処理系標準構文としての define-macro サポート (ID: 1066)

## 1. 概要 / Summary

R7RS-small 標準のマクロ機構は衛生的マクロ（`define-syntax` / `syntax-rules`）のみであり、任意の Scheme 手続きを展開時に評価する手続き的マクロや非衛生的マクロ（`define-macro`）は R7RS-small 単体では処理系の標準構文として表現できない。

将来的に Proteus が R6RS（`syntax-case`, `datum->syntax`, `syntax->datum`, `make-variable-transformer`）および標準的な手続き的マクロ基盤（または明示的リネーム型 ER-macro）をサポートした後に、外部の前処理ローダなしで通常の `(load ...)` / `(eval ...)` / AOT コンパイル経路から直接利用可能な第 1 級構文として `define-macro` を処理系へ統合する。

それまでの先行措置として、R7RS-small 標準（`read` + `eval`）のみを用いた前処理ローダによる実現は [Issue #1067](closed/1000-1499/1067-implement-r7rs-define-macro-loader-for-proteus-bootstrap.md) にて先に実施する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [closed/1000-1499/1063-improve-proteus-jit-interpreter-r7rs-conformance.md](closed/1000-1499/1063-improve-proteus-jit-interpreter-r7rs-conformance.md)
  - [closed/1064-improve-proteus-aot-compiler-r7rs-conformance.md](closed/1000-1499/1064-improve-proteus-aot-compiler-r7rs-conformance.md)
  - [1067-implement-r7rs-define-macro-loader-for-proteus-bootstrap.md](closed/1000-1499/1067-implement-r7rs-define-macro-loader-for-proteus-bootstrap.md)
  - [ref_r7rs_compliance.md](../../docs/ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [020_macro_expander.scm](../../src/frontends/scheme/020_macro_expander.scm)（R6RS `syntax-case` / 構文オブジェクト / `define-macro` ネイティブ展開連携）
- [ ] [eval.scm](../../lib/core/eval.scm)（インタプリタ環境の `syntax-case`・`define-macro` サポート）
- [ ] [bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm)（`bin/proteus-vm` 側での手続き的マクロ展開対応）
- [ ] [compile_and_go.scm](../../src/driver/compile_and_go.scm)（CNG セッションマクロテーブル統合）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1066-implement-r6rs-syntax-case-and-native-define-macro`

1. （将来 R6RS サポート完了後、`/polish-issue` フェーズで設計詳細・手順を策定）

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] R6RS `syntax-case`（`syntax` / `quasisyntax` / `datum->syntax` / `syntax->datum`）が動作し、その上で処理系標準構文として `define-macro` を定義・利用できること
- [ ] `make test_r7rs_jit_cng test_r7rs_aot` の R7RS-small 完全準拠（923/923 PASS）に回帰がないこと
