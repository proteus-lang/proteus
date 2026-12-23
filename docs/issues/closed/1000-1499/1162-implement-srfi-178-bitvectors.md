---
ID: 1162
種別: Feature
優先度: Medium
ステータス: Closed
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
- [ ] `tests/srfi/test_srfi_178.scm`（新規）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1162-implement-srfi-178-bitvectors`

1. **`lib/core/bitvector.scm` の実装（Proteus 自己ホスティング・`(scheme base)` 準拠）**:
   - 内部表現: `(vector 'srfi178-bitvector bit-len bytevector-buf)`（8 bit パック済みバイトベクタ＋ビット長）。
   - 境界・引数検証（CWE-20 / CWE-125）を徹底し、2 引数 `+`/`*`、第一級プリミティブ参照なし、`car`/`cdr` のみ（`cadddr` 等なし）で構成する。
   - **提供 API 群**:
     - ビット変換: `bit->integer`, `bit->boolean`
     - コンストラクタ: `make-bitvector`, `bitvector`, `bitvector-unfold`, `bitvector-unfold-right`, `bitvector-copy`, `bitvector-reverse-copy`, `bitvector-append`, `bitvector-concatenate`
     - 述語・セレクタ・ミューテータ: `bitvector?`, `bitvector-empty?`, `bitvector=`, `bitvector-length`, `bitvector-ref/int`, `bitvector-ref/bool`, `bitvector-set!`, `bitvector-swap!`, `bitvector-reverse!`, `bitvector-copy!`, `bitvector-reverse-copy!`, `bitvector-fill!`
     - 変換: `bitvector->list/int`, `bitvector->list/bool`, `reverse-bitvector->list/int`, `reverse-bitvector->list/bool`, `list->bitvector`, `reverse-list->bitvector`, `bitvector->vector/int`, `bitvector->vector/bool`, `vector->bitvector`, `bitvector->string`, `string->bitvector`, `bitvector->integer`, `integer->bitvector`
     - 高階・走査・ビット演算・フィールド演算: `bitvector-fold/int`, `bitvector-fold/bool`, `bitvector-fold-right/int`, `bitvector-fold-right/bool`, `bitvector-map/int`, `bitvector-map/bool`, `bitvector-for-each/int`, `bitvector-for-each/bool`, `bitvector-count`, `bitvector-count-run`, `bitvector-if`, `bitvector-first-bit`, `bitvector-not`, `bitvector-not!`, `bitvector-and`, `bitvector-ior`, `bitvector-xor`, `bitvector-eqv`, `bitvector-nand`, `bitvector-nor`, `bitvector-andc1`, `bitvector-andc2`, `bitvector-orc1`, `bitvector-orc2`, `bitvector-logical-shift`, `bitvector-field-any?`, `bitvector-field-every?`, `bitvector-field-clear`, `bitvector-field-set`, `bitvector-field-replace`, `bitvector-field-rotate`, `bitvector-field-flip`
2. **`lib/srfi/178.sld` の作成とビルド登録**:
   - `(srfi 178)` を定義し、`(include "../core/bitvector.scm")` で全識別子をエクスポート。`mk/sources.mk`（`PROTEUS_LARGE_LIBS` / `INTERP_LARGE_LIBS`）へ `lib/core/bitvector.scm` を登録する。
3. **テストと準拠表更新**:
   - `tests/srfi/test_srfi_178.scm` を作成し、全 4 実行モード（`bin/proteus`, `--no-jit`, `bin/proteus-vm`, AOT ELF）で検証する。
   - `docs/ref_r7rs_compliance.md` L393 の SRFI 178 ステータスを `◎` に更新する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(srfi 178)` が AOT ELF / `bin/proteus` / `--no-jit` / `bin/proteus-vm` で利用可能であること
- [x] `tests/srfi/test_srfi_178.scm` が全 4 実行モードで 57/57 (100%) PASS すること
- [x] `docs/ref_r7rs_compliance.md` の SRFI 178 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`（550 ファイル）, `make test_lint_sexpr`（27/27）が PASS すること
