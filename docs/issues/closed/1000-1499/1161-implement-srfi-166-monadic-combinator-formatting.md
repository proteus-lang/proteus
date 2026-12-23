---
ID: 1161
種別: Feature
優先度: Medium
ステータス: Closed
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
  - 関連 Issue: [1153-implement-srfi-159-combinator-formatting-and-scheme-show.md](closed/1000-1499/1153-implement-srfi-159-combinator-formatting-and-scheme-show.md)（クローズ済み・SRFI 159 基盤再利用可能）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/show_srfi166.scm`（新規）
- [ ] `lib/srfi/166.sld`・`lib/srfi/166/{base,color,columnar,unicode,pretty,show}.sld`（新規）
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/test_srfi_166.scm`（新規）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1161-implement-srfi-166-monadic-combinator-formatting`

1. **SRFI 166 差分・拡張モジュール (`lib/core/show_srfi166.scm`) の実装**:
   - 既存の SRFI 159 実装 (`lib/core/show.scm`, `show_color.scm`, `show_columnar.scm`, `show_unicode.scm`) を SSOT として再利用し、SRFI 166 固有の差分・拡張 API（`written-shared`, `pretty-shared`, `as-italic`, `as-true-color`, `upcase`, `downcase`, `make-state-variable` 等）を `lib/core/show_srfi166.scm` に実装し、`mk/sources.mk`（`PROTEUS_LARGE_LIBS` / `INTERP_LARGE_LIBS`）へ登録する。
2. **`(srfi 166)` ファミリ定義 (`lib/srfi/166.sld` および `lib/srfi/166/{base,color,columnar,unicode,pretty,show}.sld`) の作成**:
   - 各サブライブラリで `(srfi 159 ...)` の全識別子を重複実装せずに re-export し、SRFI 166 追加識別子を加えて公開する。
   - `(srfi 166)` および `(srfi 166 show)` を統合エントリとして提供する。
3. **テストと準拠表更新**:
   - `tests/srfi/test_srfi_166.scm` を新設し、`(srfi 166)` および各サブライブラリ（`base`, `color`, `columnar`, `unicode`, `pretty`, `show`）の主要機能・SRFI 166 固有 API を全 4 実行モード（`bin/proteus`, `--no-jit`, `bin/proteus-vm`, AOT）で検証する。
   - `docs/ref_r7rs_compliance.md` L391 の SRFI 166 ステータスを `◎` に更新する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(srfi 166)` および関連サブライブラリ（`base`, `color`, `columnar`, `unicode`, `pretty`, `show`）が AOT ELF / `bin/proteus` / `--no-jit` / `bin/proteus-vm` で利用可能であること
- [x] `tests/srfi/test_srfi_166.scm` が全 4 実行モードで 28/28 (100%) PASS すること
- [x] `docs/ref_r7rs_compliance.md` の SRFI 166 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`（549 ファイル）, `make test_lint_sexpr`（27/27）が PASS すること
