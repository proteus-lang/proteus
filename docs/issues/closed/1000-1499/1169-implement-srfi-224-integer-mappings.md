---
ID: 1169
種別: Feature
優先度: Medium
ステータス: Closed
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

- [x] `lib/core/fxmapping.scm`（新規: 永続サイズ付き平衡二分探索木（Adams Split/Join）ベース `<fxmapping>` および SRFI 224 全 67 手続き実装、`;; §...` セクションコメント付き）
- [x] `lib/srfi/224.sld`（新規: `(srfi 224)` ライブラリ定義、67 シンボル export、`Traceability: docs/ref_r7rs_compliance.md` ヘッダ付き）
- [x] `tests/srfi/test_srfi_224.scm`（新規: SRFI 224 テストスイート、83/83 PASS across 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)（L404 の SRFI 224 ステータスを `×` → `◎` へ更新）

> **Note**: 純 `(scheme base)` + `(srfi 128)` の永続平衡木で符号付き整数キーを直接扱うため、`bitwise.scm` / `fixnum.scm` / `interpreter_large_libs.scm` / `eval.scm` の変更は原則不要（`mk/sources.mk` も必要時のみ）。

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1169-implement-srfi-224-integer-mappings`

1. **永続サイズ付き平衡二分探索木（Adams Split/Join）設計（`lib/core/fxmapping.scm`）**:
   - `define-record-type` で `<fxmapping>`（`root`）および内部ノード `<fxm-node>`（`key`, `val`, `size`, `left`, `right`）を定義する。
   - `fxmapping-size` は $O(1)$、検索・更新・削除・最小/最大は $O(\log n)$、集合代数・`/combinator` 系・区間抽出・`fxmapping-split` は永続 `split` / `join` により実装する。
   - 値比較述語には `(srfi 128)` の `=?`（comparator）を統合する。
   - セルフホスト制約を遵守する（2 引数 `+`/`*`、第一級プリミティブ参照回避、`let rec` 回避、純 `(scheme base)` + `(srfi 128)` 互換、`;; §...` セクションコメント付与）。

2. **SRFI 224 全手続き群の実装（`lib/core/fxmapping.scm` & `lib/srfi/224.sld`）**:
   - Constructors: `fxmapping`, `fxmapping-unfold`, `fxmapping-accumulate`, `alist->fxmapping`, `alist->fxmapping/combinator`
   - Predicates: `fxmapping?`, `fxmapping-contains?`, `fxmapping-empty?`, `fxmapping-disjoint?`, `fxmapping=?`, `fxmapping<?`, `fxmapping>?`, `fxmapping<=?`, `fxmapping>=?`
   - Accessors: `fxmapping-ref`, `fxmapping-ref/default`, `fxmapping-min`, `fxmapping-max`, `fxmapping-size`
   - Updaters: `fxmapping-adjoin`, `fxmapping-adjoin/combinator`, `fxmapping-set`, `fxmapping-adjust`, `fxmapping-delete`, `fxmapping-delete-all`, `fxmapping-update`, `fxmapping-alter`, `fxmapping-delete-min`, `fxmapping-delete-max`, `fxmapping-pop-min`, `fxmapping-pop-max`
   - Whole fxmapping & iteration: `fxmapping-count`, `fxmapping-any?`, `fxmapping-every?`, `fxmapping-find`, `fxmapping-keys`, `fxmapping-values`, `fxmapping-entries`, `fxmapping-map`, `fxmapping-for-each`, `fxmapping-fold`, `fxmapping-fold-right`, `fxmapping-map->list`, `fxmapping-filter`, `fxmapping-remove`, `fxmapping-partition`, `fxmapping-relation-map`
   - Conversions: `fxmapping->alist`, `fxmapping->decreasing-alist`, `fxmapping->generator`, `fxmapping->decreasing-generator`
   - Set operations: `fxmapping-union`, `fxmapping-union/combinator`, `fxmapping-intersection`, `fxmapping-intersection/combinator`, `fxmapping-difference`, `fxmapping-xor`
   - Submappings & intervals: `fxmapping-open-interval`, `fxmapping-closed-interval`, `fxmapping-open-closed-interval`, `fxmapping-closed-open-interval`, `fxsubmapping=`, `fxsubmapping<`, `fxsubmapping<=`, `fxsubmapping>`, `fxsubmapping>=`, `fxmapping-split`
   - `lib/srfi/224.sld` に `Traceability: docs/ref_r7rs_compliance.md` ヘッダを明記する。

3. **テストスイート追加と全 4 実行モード検証（`tests/srfi/test_srfi_224.scm`）**:
   - コンストラクタ（負数キー・重複キー・`alist->fxmapping/combinator`・`fxmapping-unfold`・`fxmapping-accumulate`）・述語（SRFI 128 比較器連携）・アクセサ・更新（`adjoin`/`set`/`adjust`/`update`/`alter`/`pop-min`/`pop-max`）・高階反復/分割・集合演算（`/combinator` 含む）・区間 4 種/部分マップ 5 種/`fxmapping-split`・昇順/降順 alist & generator 変換を網羅する。
   - 検証モード: `bin/proteus`、`bin/proteus --no-jit`、`bin/proteus-vm`、`./build/proteus-modular --target=elf`。

4. **ドキュメント・品質ゲート**:
   - [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) L404 を `◎` / `(srfi 224)` へ更新する。
   - `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`build/verify_r7rs_traceability` を確認する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(srfi 224)` が 4 実行モード（`bin/proteus` / `bin/proteus --no-jit` / `bin/proteus-vm` / `./build/proteus-modular --target=elf`）で利用可能であること
- [x] `tests/srfi/test_srfi_224.scm` が全 4 実行モードで 100% PASS すること（83 passed, 0 failed × 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) の SRFI 224 ステータスが `◎` / `(srfi 224)` に更新されていること
- [x] `make verify_zero_gauche`、`make lint_sexpr`（550 files）、`make test_lint_sexpr`（27/27）が PASS すること（および `lib/srfi/224.sld` / `lib/core/fxmapping.scm` のトレーサビリティ要件を満たすこと）

### 検証記録 / Verification Notes
- `bin/proteus tests/srfi/test_srfi_224.scm`: `83 passed, 0 failed` (`rc=0`)
- `bin/proteus --no-jit tests/srfi/test_srfi_224.scm`: `83 passed, 0 failed` (`rc=0`)
- `bin/proteus-vm tests/srfi/test_srfi_224.scm`: `83 passed, 0 failed` (`rc=0`)
- `./build/proteus-modular --target=elf -o build/test_srfi_224 tests/srfi/test_srfi_224.scm && ./build/test_srfi_224`: `83 passed, 0 failed` (`rc=0`)
- `make verify_zero_gauche` / `make lint_sexpr` (550 files) / `make test_lint_sexpr` (27/27): PASS
- `build/verify_r7rs_traceability`: `lib/srfi/224.sld` / `lib/core/fxmapping.scm` ともエラー 0 件（既存の #1155〜#1162 由来 19 件は本 Issue 範囲外のため未変更）
- `./bootstrap.sh`: コンパイラ本体未変更のため未実行
