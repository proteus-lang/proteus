---
ID: 1170
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 225 汎用辞書インターフェース（Dictionaries）の実装 (ID: 1170)

## 1. 概要 / Summary

R7RS-large Orange / Hypnos Docket 仕様である **SRFI 225（Dictionaries）** を実装する。
ハッシュテーブル（SRFI 125）、不変マップ（SRFI 146）、連想リスト（alist）等の多様な辞書実装を統一 DTO（Dictionary Type Object / `dto`）経由で透過的に操作する汎用辞書プロトコル（`dict-ref`, `dict-set!`, `dict-adjoin`, `dict-delete`, `dict-map`, `dict-for-each` 等）を提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.4 Orange / Hypnos Docket / SRFI 225）
  - [SRFI 225 公式仕様](https://srfi.schemers.org/srfi-225/srfi-225.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/dictionary.scm`（新規）
- [ ] `lib/srfi/225.sld`（新規）
- [ ] [`lib/core/hashtable.scm`](../../lib/core/hashtable.scm)
- [ ] [`lib/core/mapping.scm`](../../lib/core/mapping.scm)
- [ ] [`lib/core/list.scm`](../../lib/core/list.scm)
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/`（SRFI 225 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1170-implement-srfi-225-generic-dictionary-operations`

1. （`/polish-issue` フェーズで DTO プロトコル設計および組込み DTO 定義一覧を策定）
   - `make-dto` によるディスパッチ機構と、alist / hash-table / mapping / hashmap 向け標準 DTO 群を実装する。
   - `(srfi 225)` ライブラリ定義を整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 225)` が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] SRFI 64 ベースの SRFI 225 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 225 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
