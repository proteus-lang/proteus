---
ID: 1171
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] SRFI 228 合成比較器（Composing Comparators）ライブラリの実装 (ID: 1171)

## 1. 概要 / Summary

R7RS-large Orange / Hypnos Docket 仕様である **SRFI 228（Composing Comparators）** を実装する。
既存の SRFI 128 第一級比較器（[`lib/core/comparator.scm`](../../lib/core/comparator.scm)）を基盤として、ラッパー・直積（複数フィールドの辞書式比較）・直和（排他型比較）の比較器を宣言的に合成する `make-wrapper-comparator`, `make-product-comparator`, `make-sum-comparator`, `comparator-one`, `comparator-zero` を提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.4 Orange / Hypnos Docket / SRFI 228）
  - [SRFI 228 公式仕様](https://srfi.schemers.org/srfi-228/srfi-228.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] `lib/core/comparator_srfi228.scm`（新規: SRFI 228 公式全 5 シンボル実装、`;; §...` セクションコメント付き）
- [x] `lib/srfi/228.sld`（新規: `(srfi 228)` ライブラリ定義、5 シンボル export、`Traceability: docs/ref_r7rs_compliance.md` ヘッダ付き）
- [x] `tests/srfi/test_srfi_228.scm`（新規: SRFI 228 テストスイート、37/37 PASS across 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)（L406 の SRFI 228 ステータスを `×` → `◎` へ更新）

> **Note**: 既存の `(srfi 128)` を import して合成するため、`comparator.scm` / `interpreter_large_libs.scm` / `eval.scm` の変更は原則不要（`mk/sources.mk` も必要時のみ）。

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1171-implement-srfi-228-composing-comparators`

1. **SRFI 128 基盤上の合成比較器設計（`lib/core/comparator_srfi228.scm`）**:
   - `comparator-one`: 任意の値を受け入れ全要素同値・順序 `#f`・ハッシュ `0` を返す直積の単位元比較器。
   - `comparator-zero`: すべての値を拒否する（type-test `#f`、比較/ハッシュ呼出時エラー）直和の単位元比較器。
   - `make-wrapper-comparator` `(type-test unwrap contents-comparator)`: ラップ型の型検査・展開・等価/順序/ハッシュ委譲（`comparator-ordered?` / `comparator-hashable?` を正確に伝播）。
   - `make-product-comparator` `(comparator ...)`: 0 引数時は `comparator-one`。全比較器が型適合で等価、順序は辞書式（全比較器が ordered 時のみ）、ハッシュは `(remainder (+ (* acc 31) h) (hash-bound))` で合成（全比較器が hashable 時のみ）。
   - `make-sum-comparator` `(comparator ...)`: 0 引数時は `comparator-zero`。最初に型適合する比較器のインデックスで直和タグを決定し、インデックス優先の辞書式順序・ハッシュを提供する（全比較器が ordered / hashable 時のみ）。
   - セルフホスト制約を遵守する（2 引数 `+`/`*`、第一級プリミティブ参照回避、`let rec` 回避、純 `(scheme base)` + `(srfi 128)` 互換、`;; §...` セクションコメント付与）。

2. **ライブラリ定義（`lib/srfi/228.sld`）**:
   - 公式全 5 シンボル（`make-wrapper-comparator`, `make-product-comparator`, `make-sum-comparator`, `comparator-one`, `comparator-zero`）を export し、`Traceability: docs/ref_r7rs_compliance.md` ヘッダを明記する。

3. **テストスイート追加と全 4 実行モード検証（`tests/srfi/test_srfi_228.scm`）**:
   - `comparator-one` / `comparator-zero`（0 引数 product/sum 一致含む）、レコード型に対する `make-wrapper-comparator` + `make-product-comparator` による複数フィールド辞書式比較、異種型に対する `make-sum-comparator`、ordered/hashable フラグ伝播（非順序/非ハッシュ比較器混在時 `#f`）を網羅する。
   - 検証モード: `bin/proteus`、`bin/proteus --no-jit`、`bin/proteus-vm`、`./build/proteus-modular --target=elf`。

4. **ドキュメント・品質ゲート**:
   - [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) L406 を `◎` / `(srfi 228)` へ更新する。
   - `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`build/verify_r7rs_traceability` を確認する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(srfi 228)` が 4 実行モード（`bin/proteus` / `bin/proteus --no-jit` / `bin/proteus-vm` / `./build/proteus-modular --target=elf`）で利用可能であること
- [x] `tests/srfi/test_srfi_228.scm` が全 4 実行モードで 100% PASS すること（37 passed, 0 failed × 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) の SRFI 228 ステータスが `◎` / `(srfi 228)` に更新されていること
- [x] `make verify_zero_gauche`、`make lint_sexpr`（550 files）、`make test_lint_sexpr`（27/27）が PASS すること（および `lib/srfi/228.sld` / `lib/core/comparator_srfi228.scm` のトレーサビリティ要件を満たすこと）

### 検証記録 / Verification Notes
- `bin/proteus tests/srfi/test_srfi_228.scm`: `37 passed, 0 failed` (`rc=0`)
- `bin/proteus --no-jit tests/srfi/test_srfi_228.scm`: `37 passed, 0 failed` (`rc=0`)
- `bin/proteus-vm tests/srfi/test_srfi_228.scm`: `37 passed, 0 failed` (`rc=0`)
- `./build/proteus-modular --target=elf -o build/test_srfi_228 tests/srfi/test_srfi_228.scm && ./build/test_srfi_228`: `37 passed, 0 failed` (`rc=0`)
- `make verify_zero_gauche` / `make lint_sexpr` (550 files) / `make test_lint_sexpr` (27/27): PASS
- `build/verify_r7rs_traceability`: `lib/srfi/228.sld` / `lib/core/comparator_srfi228.scm` ともエラー 0 件（既存の #1155〜#1162 由来 19 件は本 Issue 範囲外のため未変更）
- `./bootstrap.sh`: コンパイラ本体未変更のため未実行
