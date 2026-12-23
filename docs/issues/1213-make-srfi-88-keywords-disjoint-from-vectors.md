---
ID: 1213
種別: Bug
優先度: High
ステータス: Open (New)
---

# [BUG/SEC] SRFI 88 キーワードオブジェクトの vector? 非ディスジョイント不具合の修正 (ID: 1213)

## 1. 概要 / Summary
`lib/core/keyword.scm` がキーワードを通常の 2 要素ベクタ `#(%proteus-keyword-tag "foo")` で表現しており、`vector?` から除外されていない。そのため `(vector? foo:)` が `#t` を返し、`vector-set!` でインターン済みキーワードが破壊できるほか、`lib/core/comparator.scm` でもベクタ型として分類される。SRFI 88 仕様および `docs/ref_r7rs_compliance.md` の「ディスジョイント型」記載と乖離している。

### 再現手順 / Steps to Reproduce
1. `./bin/proteus-vm -e '(import (srfi 88)) (display (list (keyword? foo:) (vector? foo:) (symbol? foo:) (eq? foo: (string->keyword "foo")))) (newline)'` を実行する。
2. 出力が `(#t #t #f #t)` となり、`vector?` が `#t` を返すことを確認する（`./bin/proteus` でも同様）。

### 再現環境 / Environment
- OS / Env: Linux x86-64 / `develop` (`b49a8ff`)
- File: `lib/core/keyword.scm`, `lib/core/predicates.scm`, `lib/core/equality.scm`, `lib/core/comparator.scm`, `src/lir/129_lir_primitives.scm`

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [keyword.scm](../../lib/core/keyword.scm)
- [ ] [predicates.scm](../../lib/core/predicates.scm)
- [ ] [equality.scm](../../lib/core/equality.scm)
- [ ] [comparator.scm](../../lib/core/comparator.scm)
- [ ] [129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm)
- [ ] [test_srfi_88.scm](../../tests/srfi/test_srfi_88.scm)
- [ ] [ref_r7rs_compliance.md](../ref_r7rs_compliance.md)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
<!-- `/polish-issue` フェーズで詳細化 -->

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: （`/polish-issue` フェーズで詳細化）
* **恒久対策 (Permanent Fix)**: （`/polish-issue` フェーズで詳細化）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1213-make-srfi-88-keywords-disjoint-from-vectors`

1. （`/polish-issue` フェーズで詳細化）

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] `(keyword? foo:)` が `#t` かつ `(vector? foo:)` / `(symbol? foo:)` / `(string? foo:)` 等がすべて `#f` を返すこと
- [ ] `vector-set!` 等のベクタ操作でインターン済みキーワードが破壊できないこと
- [ ] `tests/srfi/test_srfi_88.scm` にディスジョイント性検証が追加され、全実行系で PASS すること
