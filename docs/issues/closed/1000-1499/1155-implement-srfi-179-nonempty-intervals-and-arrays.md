---
ID: 1155
種別: Feature
優先度: Medium
ステータス: Closed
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
  - 関連 Issue: [1154-implement-srfi-160-homogeneous-numeric-vectors.md](closed/1000-1499/1154-implement-srfi-160-homogeneous-numeric-vectors.md)（クローズ済み・SRFI 160 基盤利用可能）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/array.scm`（新規）
- [ ] `lib/srfi/179.sld`（新規）
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/test_srfi_179.scm`（新規）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1155-implement-srfi-179-nonempty-intervals-and-arrays`

1. **`lib/core/array.scm` の実装（Proteus 自己ホスティングサブセット準拠）**:
   - **Intervals**: `make-interval`, `interval?`, `interval-dimension`, `interval-lower-bound`, `interval-upper-bound`, `interval-lower-bounds->list`, `interval-upper-bounds->list`, `interval-lower-bounds->vector`, `interval-upper-bounds->vector`, `interval-volume`, `interval=`, `interval-subset?`, `interval-contains-multi-index?`, `interval-projections`, `interval-for-each`, `interval-dilate`, `interval-intersect`, `interval-translate`, `interval-permute`, `interval-scale`, `interval-cartesian-product`
   - **Storage Classes**: `make-storage-class`, `storage-class?`, `storage-class-{getter,setter,checker,maker,copier,length,default}`, および `generic-storage-class` / SRFI 160 連携ストレージクラス（`s8`, `u8`, `s16`, `u16`, `s32`, `u32`, `s64`, `u64`, `f32`, `f64`, `c64`, `c128`）
   - **Arrays**: `make-array`, `array?`, `array-domain`, `array-getter`, `array-setter`, `array-dimension`, `mutable-array?`, `array-ref`, `array-set!`, `array-freeze!`, `specialized-array-default-safe?`, `specialized-array-default-mutable?`
   - **Specialized & Conversion**: `make-specialized-array`, `specialized-array?`, `array-storage-class`, `array-indexer`, `array-body`, `array-safe?`, `array-copy`, `array-curry`, `array-extract`, `array-tile`, `array-translate`, `array-permute`, `array-reverse`, `array-sample`, `array-outer-product`, `array-inner-product`, `array-map`, `array-for-each`, `array-fold`, `array-fold-right`, `array-reduce`, `array-any`, `array-every`, `array->list`, `list->array`, `array->vector`, `vector->array`, `array-assign!`, `array-stack!`, `array-append`
   - **安全性（CWE-20 / CWE-125）**: 非空間隔（`lower < upper`）およびインデックス範囲外チェックを徹底する。
2. **`lib/srfi/179.sld` の作成と各ビルド・実行系への登録**:
   - `mk/sources.mk`, `src/driver/interpreter_large_libs.scm`, `lib/core/eval.scm` に登録する。
3. **テストと検証**:
   - `tests/srfi/test_srfi_179.scm` を作成し、AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で検証する。
   - `docs/ref_r7rs_compliance.md` の SRFI 179 ステータスを `◎` に更新する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 179)` が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] `tests/srfi/test_srfi_179.scm` が全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 179 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
