---
ID: 1165
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 209 列挙型・列挙集合（Enums and Enum Sets）ライブラリの実装 (ID: 1165)

## 1. 概要 / Summary

R7RS-large Orange / Hypnos Docket 仕様である **SRFI 209（Enums and Enum Sets）** を実装する。
型安全なシンボリック列挙型（`make-enum-type`, `define-enum`, `enum-name`, `enum-ordinal`, `enum-value`）および効率的ビットマスク／整数集合基盤の列挙集合（`enum-set`, `define-enum-set-type`, 集合代数演算・SRFI 128 比較器連携）を提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.4 Orange / Hypnos Docket / SRFI 209）
  - [SRFI 209 公式仕様](https://srfi.schemers.org/srfi-209/srfi-209.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/enum.scm`（新規）
- [ ] `lib/srfi/209.sld`（新規）
- [ ] [`lib/core/comparator.scm`](../../lib/core/comparator.scm)
- [ ] [`lib/core/bitwise.scm`](../../lib/core/bitwise.scm)
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/`（SRFI 209 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1165-implement-srfi-209-enums-and-enum-sets`

1. （`/polish-issue` フェーズで `<enum-type>` / `<enum>` / `<enum-set>` レコード設計および `define-enum` マクロ展開を策定）
   - 序数ビットマスクによる高速 `enum-set` 演算および列挙型定義マクロ群を実装する。
   - `(srfi 209)` ライブラリ定義を整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 209)` が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] SRFI 64 ベースの SRFI 209 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 209 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
