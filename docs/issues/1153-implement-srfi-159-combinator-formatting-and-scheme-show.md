---
ID: 1153
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 159 / (scheme show) コンビネータ書式化出力エンジンの実装 (ID: 1153)

## 1. 概要 / Summary

R7RS-large Tangerine Edition 必須ライブラリである **SRFI 159 / `(scheme show)`** を実装する。
モナディックなフォーマッタ合成（`show`, `each`, `displayed`, `written`, `numeric`, `padded`, `trimmed`, `columnar`, `wrapped` 等）およびサブライブラリ群（`base`, `color`, `columnar`, `unicode`, `pretty`）を提供し、宣言的かつ組み合わせ可能なテキスト・数値・カラムレイアウト書式化を可能にする。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.2 Tangerine Edition / SRFI 159）
  - [SRFI 159 公式仕様](https://srfi.schemers.org/srfi-159/srfi-159.html)
  - 関連 Issue: [1161-implement-srfi-166-monadic-combinator-formatting.md](1161-implement-srfi-166-monadic-combinator-formatting.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/show.scm`（新規）
- [ ] `lib/srfi/159.sld`（新規）
- [ ] `lib/scheme/show.sld`・`lib/scheme/show/*.sld`（新規）
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/`（SRFI 159 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1153-implement-srfi-159-combinator-formatting-and-scheme-show`

1. （`/polish-issue` フェーズで詳細な設計・サブライブラリ分割・環境モナド仕様を策定）
   - 状態変数環境（`fn`, `with`, `forked`）と標準フォーマッタコンビネータ群を実装する。
   - `(srfi 159)` および `(scheme show ...)` サブライブラリ定義を整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 159)` および `(scheme show ...)` が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] SRFI 64 ベースの SRFI 159 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 159 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
