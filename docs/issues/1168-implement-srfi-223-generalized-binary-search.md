---
ID: 1168
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 223 汎用二分探索（Generalized Binary Search）ライブラリの実装 (ID: 1168)

## 1. 概要 / Summary

R7RS-large Orange / Hypnos Docket 仕様である **SRFI 223（Generalized Binary Search）** を実装する。
インデックス付き任意シーケンス（およびベクタ）に対する汎用二分探索手続き群（`bisect-left`, `bisect-right`, `vector-bisect-left`, `vector-bisect-right`）を提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.4 Orange / Hypnos Docket / SRFI 223）
  - [SRFI 223 公式仕様](https://srfi.schemers.org/srfi-223/srfi-223.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/bisect.scm`（新規）
- [ ] `lib/srfi/223.sld`（新規）
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/`（SRFI 223 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1168-implement-srfi-223-generalized-binary-search`

1. （`/polish-issue` フェーズでオプショナル範囲引数・オーバーフロー安全中点計算仕様を策定）
   - 汎用 `bisect-left`/`bisect-right` およびベクタ特化版を実装し、オプショナル開始・終了インデックスをサポートする。
   - `(srfi 223)` ライブラリ定義を整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 223)` が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] SRFI 64 ベースの SRFI 223 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 223 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
