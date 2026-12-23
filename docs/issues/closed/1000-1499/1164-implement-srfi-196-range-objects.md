---
ID: 1164
種別: Feature
優先度: Medium
ステータス: Closed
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

- [x] `lib/core/range.scm`（新規: `<range>` レコード型・SRFI 196 全 43 手続き実装、`;; §...` セクションコメント付き）
- [x] `lib/srfi/196.sld`（新規: `(srfi 196)` ライブラリ定義、`Traceability: docs/ref_r7rs_compliance.md` ヘッダ付き）
- [x] `tests/srfi/test_srfi_196.scm`（新規: SRFI 196 テストスイート、70/70 PASS across 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)（L397 の SRFI 196 ステータスを `×` → `◎` へ更新）

> **Note**: `.sld` + `(include "../core/range.scm")` 形式で全 4 実行モードから自動ロードできるため、原則として `src/driver/interpreter_large_libs.scm` や `lib/core/eval.scm` の変更は不要（`mk/sources.mk` も必要時のみ追加）。

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1164-implement-srfi-196-range-objects`

1. **データ構造とインデクサ設計（`lib/core/range.scm`）**:
   - `define-record-type` で `<range>`（`start-index`, `length`, `indexer`, `complexity`）を定義する。
   - `subrange` / `range-take` / `range-drop` / `range-reverse` は新しい開始オフセットまたはインデクサ合成により $O(1)$ 空間で生成する（複雑度 `complexity` が閾値を超えた場合はベクタ実体化してルックアップ劣化を防止）。
   - `range-append` はセグメント長を二分探索または線形ディスパッチし、複数範囲を $O(1)$ 追加空間で連結する。
   - セルフホスト制約を遵守する（2 引数 `+`/`*`、プリミティブの第一級参照回避、`let rec` 回避、`caddr`/`cdddr` 等の純 `(scheme base)` 非互換回避、`;; §...` セクションコメント付与）。

2. **SRFI 196 全手続き群の実装（`lib/core/range.scm` & `lib/srfi/196.sld`）**:
   - Constructors: `range`, `numeric-range`, `iota-range`, `vector-range`, `string-range`, `range-append`
   - Predicates & Accessors: `range?`, `range=?`, `range-length`, `range-ref`, `range-first`, `range-last`
   - Iteration & Slicing: `range-split-at`, `subrange`, `range-segment`, `range-take`, `range-take-right`, `range-drop`, `range-drop-right`, `range-count`, `range-map->list`, `range-map->vector`, `range-for-each`, `range-fold`, `range-fold-right`, `range-any`, `range-every`, `range-filter`, `range-filter->list`, `range-remove`, `range-remove->list`, `range-reverse`
   - Searching: `range-index`, `range-index-right`, `range-take-while`, `range-take-while-right`, `range-drop-while`, `range-drop-while-right`
   - Conversions: `range->list`, `range->vector`, `range->string`, `vector->range`, `range->generator`
   - `lib/srfi/196.sld` に `Traceability: docs/ref_r7rs_compliance.md` ヘッダを明記する。

3. **テストスイート追加と全 4 実行モード検証（`tests/srfi/test_srfi_196.scm`）**:
   - 全コンストラクタ・境界条件（空範囲・負ステップ・浮動小数点ステップ）・`subrange` / `range-split-at` / `range-append` / `range-reverse`・高階関数・探索・変換（`range->generator` 含む）を網羅する。
   - 検証モード: `bin/proteus`、`bin/proteus --no-jit`、`bin/proteus-vm`、`./build/proteus-modular --target=elf`。

4. **ドキュメント・品質ゲート**:
   - [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) L397 の SRFI 196 ステータスを `◎` / `(srfi 196)` へ更新する。
   - `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr` を実行する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(srfi 196)` が 4 実行モード（`bin/proteus` / `bin/proteus --no-jit` / `bin/proteus-vm` / `./build/proteus-modular --target=elf`）で利用可能であること
- [x] `tests/srfi/test_srfi_196.scm` が全 4 実行モードで 100% PASS すること（70 passed, 0 failed × 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) の SRFI 196 ステータスが `◎` / `(srfi 196)` に更新されていること
- [x] `make verify_zero_gauche`、`make lint_sexpr`（550 files）、`make test_lint_sexpr`（27/27）が PASS すること（および `lib/srfi/196.sld` / `lib/core/range.scm` のトレーサビリティ要件を満たすこと）

### 検証記録 / Verification Notes
- `bin/proteus tests/srfi/test_srfi_196.scm`: `70 passed, 0 failed` (`rc=0`)
- `bin/proteus --no-jit tests/srfi/test_srfi_196.scm`: `70 passed, 0 failed` (`rc=0`)
- `bin/proteus-vm tests/srfi/test_srfi_196.scm`: `70 passed, 0 failed` (`rc=0`)
- `./build/proteus-modular --target=elf -o build/test_srfi_196 tests/srfi/test_srfi_196.scm && ./build/test_srfi_196`: `70 passed, 0 failed` (`rc=0`)
- `make verify_zero_gauche` / `make lint_sexpr` (550 files) / `make test_lint_sexpr` (27/27): PASS
- `build/verify_r7rs_traceability`: `lib/srfi/196.sld` / `lib/core/range.scm` ともエラー 0 件（既存の #1155〜#1162 由来 19 件は本 Issue 範囲外のため未変更）
- `./bootstrap.sh`: コンパイラ本体未変更のため未実行
