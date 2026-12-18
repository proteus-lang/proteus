---
ID: 1164
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 196 範囲オブジェクト（Range Objects）ライブラリの実装 (ID: 1164)

## 1. 概要 / Summary

R7RS-large Orange / Hypnos Docket 仕様である **SRFI 196（Range Objects）** を実装する。
インデックス指定可能かつ $O(1)$ 空間で表現可能な計算可能遅延シーケンス型（`range`, `numeric-range`, `iota-range`, `vector-range`, `string-range`, `subrange`, `range-ref`, `range-map`, `range-fold`, `range-filter` 等）を提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.4 Orange / Hypnos Docket / SRFI 196）
  - [SRFI 196 公式仕様](https://srfi.schemers.org/srfi-196/srfi-196.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/range.scm`（新規）
- [ ] `lib/srfi/196.sld`（新規）
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/`（SRFI 196 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1164-implement-srfi-196-range-objects`

1. （`/polish-issue` フェーズで `<range>` レコード設計・インデクサ合成・`subrange` 最適化方針を策定）
   - 開始値/長さとインデクサ手続きを保持する `<range>` 型および SRFI 196 全手続きを実装する。
   - `(srfi 196)` ライブラリ定義を整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 196)` が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] SRFI 64 ベースの SRFI 196 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 196 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
