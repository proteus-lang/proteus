---
ID: 1158
種別: Feature
優先度: Medium
ステータス: Open (New)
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
- [ ] `tests/srfi/`（SRFI 210 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1158-implement-srfi-210-procedures-and-syntax-for-multiple-values`

1. （`/polish-issue` フェーズで既存の `values` / `call-with-values` / `box` 連携および構文マクロ展開設計を策定）
   - 多値受け渡し構文（`with-values`, `case-receive`, `set!-values`, `bind*`）を衛生マクロまたは脱糖パスとして実装し、多値生成・分解手続き群を提供する。
   - `(srfi 210)` ライブラリ定義を整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 210)` 全エクスポート構文・手続きが AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] SRFI 64 ベースの SRFI 210 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 210 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
