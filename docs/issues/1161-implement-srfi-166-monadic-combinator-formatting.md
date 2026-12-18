---
ID: 1161
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 166 モナディック・コンビネータ書式化出力（Monadic Formatting）の実装 (ID: 1161)

## 1. 概要 / Summary

R7RS-large Orange / Hypnos Docket 仕様である **SRFI 166（Monadic Formatting）** を実装する。
SRFI 159 の拡張・後継仕様として、モナディック書式化コアおよび各種サブライブラリ（`(srfi 166 base)`, `color`, `columnar`, `unicode`, `pretty`, `show`）を提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.4 Orange / Hypnos Docket / SRFI 166）
  - [SRFI 166 公式仕様](https://srfi.schemers.org/srfi-166/srfi-166.html)
  - 関連 Issue: [1153-implement-srfi-159-combinator-formatting-and-scheme-show.md](1153-implement-srfi-159-combinator-formatting-and-scheme-show.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/show_srfi166.scm`（新規）
- [ ] `lib/srfi/166.sld`・`lib/srfi/166/*.sld`（新規）
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/`（SRFI 166 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1161-implement-srfi-166-monadic-combinator-formatting`

1. （`/polish-issue` フェーズで SRFI 159 との共通コード・差分仕様およびサブライブラリ構成を策定）
   - 状態変数環境・カスタムフォーマットコンビネータ・ANSI カラー・カラム整形・Pretty Printer を実装する。
   - `(srfi 166)` ファミリ定義を整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 166)` および関連サブライブラリが AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] SRFI 64 ベースの SRFI 166 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 166 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
