---
ID: 1154
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 160 / (scheme vector @) 均質数値ベクタ群（base・s8〜c128）の完全実装 (ID: 1154)

## 1. 概要 / Summary

現状 `u8`（バイトベクタ）のみ部分サポート（`△`）となっている R7RS-large Tangerine Edition 必須ライブラリ **SRFI 160 / `(scheme vector @)`** について、`base, u8, s8, u16, s16, u32, s32, u64, s64, f32, f64, c64, c128` の全 13 サブライブラリおよび型付き均質数値ベクタ API 群を完全実装する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.2 Tangerine Edition / SRFI 160）
  - [SRFI 160 公式仕様](https://srfi.schemers.org/srfi-160/srfi-160.html)
  - 関連 Issue: [1155-implement-srfi-179-nonempty-intervals-and-arrays.md](1155-implement-srfi-179-nonempty-intervals-and-arrays.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/homovector.scm`（新規）
- [ ] `lib/srfi/160.sld`・`lib/srfi/160/*.sld`（新規）
- [ ] `lib/scheme/vector/*.sld`（新規）
- [ ] [`lib/core/bytevector.scm`](../../lib/core/bytevector.scm)
- [ ] [`lib/core/bytevector_r6rs.scm`](../../lib/core/bytevector_r6rs.scm)
- [ ] [`lib/core/ieee754.scm`](../../lib/core/ieee754.scm)
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/`（SRFI 160 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1154-implement-srfi-160-homogeneous-numeric-vectors`

1. （`/polish-issue` フェーズで詳細な内部表現・型タグ・エンディアン/IEEE 754 変換設計を策定）
   - 既存の `bytevector` / R6RS 数値コーデック・IEEE 754 変換基盤を活用して全 12 数値型ベクタ＋`base` 共通操作を実装する。
   - `(srfi 160 ...)` および `(scheme vector @)`（`base`, `u8`〜`c128`）を整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 160 ...)` および `(scheme vector @)` 全 13 ライブラリが AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] SRFI 64 ベースの SRFI 160 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 160 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
