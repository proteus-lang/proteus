---
ID: 1162
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 178 ビットベクタ（Bitvectors）ライブラリの実装 (ID: 1162)

## 1. 概要 / Summary

R7RS-large Orange / Hypnos Docket 仕様である **SRFI 178（Bitvector library）** を実装する。
1 ビット単位の論理配列型（`make-bitvector`, `bitvector`, `bitvector-ref/int`, `bitvector-ref/bool`, `bitvector-set!`, `bitvector-and`/`ior`/`xor`, ビットフィールド走査、リスト/文字列/整数/バイトベクタとの相互変換、高階反復等）を提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.4 Orange / Hypnos Docket / SRFI 178）
  - [SRFI 178 公式仕様](https://srfi.schemers.org/srfi-178/srfi-178.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/bitvector.scm`（新規）
- [ ] `lib/srfi/178.sld`（新規）
- [ ] [`lib/core/bytevector.scm`](../../lib/core/bytevector.scm)
- [ ] [`lib/core/bitwise.scm`](../../lib/core/bitwise.scm)
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/`（SRFI 178 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1162-implement-srfi-178-bitvectors`

1. （`/polish-issue` フェーズでバイトベクタベースのコンパクト内部表現・境界チェック・API 一覧を策定）
   - パック済みバイトベクタ＋ビット長レコードによる省メモリ表現で SRFI 178 全手続きを実装する。
   - `(srfi 178)` ライブラリ定義を整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 178)` が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] SRFI 64 ベースの SRFI 178 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 178 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
