---
ID: 1155
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 179 多次元配列・間隔演算ライブラリ（Nonempty Intervals and Arrays）の実装 (ID: 1155)

## 1. 概要 / Summary

R7RS-large Tangerine Edition 関連仕様である **SRFI 179（Nonempty Intervals and Arrays）** を実装する。
任意次元の非空間隔（Interval）と多次元配列（General / Specialized Array）、ストレージクラス（SRFI 160 連携）、スライス・転置・再インデックス・写像・畳み込み・変換演算を提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.2 Tangerine Edition / SRFI 179）
  - [SRFI 179 公式仕様](https://srfi.schemers.org/srfi-179/srfi-179.html)
  - 関連 Issue: [1154-implement-srfi-160-homogeneous-numeric-vectors.md](1154-implement-srfi-160-homogeneous-numeric-vectors.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/array.scm`（新規）
- [ ] `lib/srfi/179.sld`（新規）
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/`（SRFI 179 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1155-implement-srfi-179-nonempty-intervals-and-arrays`

1. （`/polish-issue` フェーズで Interval / Array レコード設計および SRFI 160 ストレージクラス連携を策定）
   - Interval 抽象、アフィン変換ベースのビュー（スライス/軸入替/ブロードキャスト）、汎用・特殊化配列を実装する。
   - `(srfi 179)` ライブラリ定義を整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 179)` が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] SRFI 64 ベースの SRFI 179 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 179 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
