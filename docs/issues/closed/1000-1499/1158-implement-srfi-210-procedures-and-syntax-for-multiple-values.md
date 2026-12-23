---
ID: 1158
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] SRFI 210 多値拡張手続き・構文群（Procedures and Syntax for Multiple Values）の実装 (ID: 1158)

## 1. 概要 / Summary

R7RS-large Yellow Docket 仕様である **SRFI 210（Procedures and Syntax for Multiple Values）** を実装する。
`apply/mv`, `call/mv`, `list/mv`, `vector/mv`, `box/mv`, `value/mv`, `coarity`, `set!-values`, `with-values`, `case-receive`, `bind/mv`, `bind/list`, `bind/box`, `bind` 等の多値操作構文および高階手続き群を提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.3 Yellow Docket / SRFI 210）
  - [SRFI 210 公式仕様](https://srfi.schemers.org/srfi-210/srfi-210.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/mv_srfi210.scm`（新規）
- [ ] [`lib/core/values.scm`](../../lib/core/values.scm)
- [ ] `lib/srfi/210.sld`（新規）
- [ ] [`src/frontends/scheme/029_desugar_dynamic.scm`](../../src/frontends/scheme/029_desugar_dynamic.scm)
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/test_srfi_210.scm`（新規）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1158-implement-srfi-210-procedures-and-syntax-for-multiple-values`

1. **`lib/core/mv_srfi210.scm` の実装（Proteus 自己ホスティングサブセット準拠）**:
   - **手続き群**: `list-values`, `vector-values`, `box-values`, `value`, `identity`, `compose-left`, `compose-right`, `map-values`, `bind/mv` 補助, `bind/list`, `bind/box`, `bind`
   - **構文群 (`syntax-rules` 衛生マクロ)**: `apply/mv`, `call/mv`, `list/mv`, `vector/mv`, `box/mv`, `value/mv`, `coarity`, `set!-values`, `with-values`, `case-receive`, `bind/mv`
   - 分割コンパイル (`interp_large_gc`) 制約に備え、プリミティブの第一級参照は `(lambda ...)` でラップし、`+`/`*` は 2 引数に統一する。
2. **`lib/srfi/210.sld` の作成とビルド登録**:
   - `(srfi 210)` ライブラリ定義を作成し、`mk/sources.mk` の `PROTEUS_LARGE_LIBS` 等へ `lib/core/mv_srfi210.scm` を登録する。
3. **テストと準拠表更新**:
   - `tests/srfi/test_srfi_210.scm` を作成し、AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` で全エクスポート構文・手続きの動作を検証する。
   - `docs/ref_r7rs_compliance.md` L376 の SRFI 210 ステータスを `◎` に更新する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(srfi 210)` 全エクスポート構文・手続きが AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` で利用可能であること
- [x] `tests/srfi/test_srfi_210.scm` が全 4 実行モードで 27/27 (100%) PASS すること
- [x] `docs/ref_r7rs_compliance.md` の SRFI 210 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`（547 ファイル）, `make test_lint_sexpr`（27/27）が PASS すること
