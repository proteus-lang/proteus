---
ID: 1169
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 224 整数マップ（Integer Mappings / fxmapping）ライブラリの実装 (ID: 1169)

## 1. 概要 / Summary

R7RS-large Orange / Hypnos Docket 仕様である **SRFI 224（Integer Mappings / fxmapping）** を実装する。
Fixnum 整数をキーとする永続 Patricia Trie ベースの連想マップ（`fxmapping`, `fxmapping-ref`, `fxmapping-adjoin`, `fxmapping-delete`, `fxmapping-union`/`intersection`/`difference`, 範囲検索・写像・畳み込み・ジェネレータ変換等）を提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.4 Orange / Hypnos Docket / SRFI 224）
  - [SRFI 224 公式仕様](https://srfi.schemers.org/srfi-224/srfi-224.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/fxmapping.scm`（新規）
- [ ] `lib/srfi/224.sld`（新規）
- [ ] [`lib/core/bitwise.scm`](../../lib/core/bitwise.scm)
- [ ] [`lib/core/fixnum.scm`](../../lib/core/fixnum.scm)
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/`（SRFI 224 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1169-implement-srfi-224-integer-mappings`

1. （`/polish-issue` フェーズで Big-Endian Patricia Trie 設計および SRFI 143/151 連携方針を策定）
   - Fixnum キー対応の永続 Patricia Trie `<fxmapping>` および SRFI 224 全手続きを実装する。
   - `(srfi 224)` ライブラリ定義を整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 224)` が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] SRFI 64 ベースの SRFI 224 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 224 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
