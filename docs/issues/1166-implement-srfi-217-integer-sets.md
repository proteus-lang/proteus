---
ID: 1166
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 217 整数集合（Integer Sets）ライブラリの実装 (ID: 1166)

## 1. 概要 / Summary

R7RS-large Orange / Hypnos Docket 仕様である **SRFI 217（Integer Sets）** を実装する。
整数を要素とする不変集合型（`iset`, `make-range-iset`, `iset-contains?`, `iset-adjoin`, `iset-delete`, `iset-union`, `iset-intersection`, `iset-difference`, `iset-xor`, 範囲検索・カーソル・反復等）を高速な Patricia 木／ビットマップ表現で提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.4 Orange / Hypnos Docket / SRFI 217）
  - [SRFI 217 公式仕様](https://srfi.schemers.org/srfi-217/srfi-217.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/iset.scm`（新規）
- [ ] `lib/srfi/217.sld`（新規）
- [ ] [`lib/core/bitwise.scm`](../../lib/core/bitwise.scm)
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/`（SRFI 217 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1166-implement-srfi-217-integer-sets`

1. （`/polish-issue` フェーズで Big-Endian Patricia Trie + リーフビットマップのデータ構造と O(log n) 集合演算を策定）
   - 符号付き整数対応の永続 Patricia Trie ベース `<iset>` および SRFI 217 全手続きを実装する。
   - `(srfi 217)` ライブラリ定義を整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 217)` が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] SRFI 64 ベースの SRFI 217 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 217 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
