---
ID: 1171
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 228 合成比較器（Composing Comparators）ライブラリの実装 (ID: 1171)

## 1. 概要 / Summary

R7RS-large Orange / Hypnos Docket 仕様である **SRFI 228（Composing Comparators）** を実装する。
既存の SRFI 128 第一級比較器（[`lib/core/comparator.scm`](../../lib/core/comparator.scm)）を基盤として、ラッパー・直積（複数フィールドの辞書式比較）・直和（排他型比較）の比較器を宣言的に合成する `make-wrapper-comparator`, `make-product-comparator`, `make-sum-comparator`, `comparator-one`, `comparator-zero` を提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.4 Orange / Hypnos Docket / SRFI 228）
  - [SRFI 228 公式仕様](https://srfi.schemers.org/srfi-228/srfi-228.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/comparator_srfi228.scm`（新規）または [`lib/core/comparator.scm`](../../lib/core/comparator.scm)
- [ ] `lib/srfi/228.sld`（新規）
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/`（SRFI 228 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1171-implement-srfi-228-composing-comparators`

1. （`/polish-issue` フェーズで既存 SRFI 128 比較器との統合仕様・ハッシュ/順序合成規則を策定）
   - `make-wrapper-comparator`・`make-product-comparator`・`make-sum-comparator`・単位元/零元比較器を実装する。
   - `(srfi 228)` ライブラリ定義を整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 228)` が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] SRFI 64 ベースの SRFI 228 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 228 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
