---
ID: 1166
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] SRFI 217 整数集合（Integer Sets）ライブラリの実装 (ID: 1166)

## 1. 概要 / Summary

R7RS-large Orange / Hypnos Docket 仕様である **SRFI 217（Integer Sets）** を実装する。
整数を要素とする不変集合型（`iset`, `make-range-iset`, `iset-contains?`, `iset-adjoin`, `iset-delete`, `iset-union`, `iset-intersection`, `iset-difference`, `iset-xor`, 範囲検索・カーソル・反復等）を高速な Patricia 木／ビットマップ表現で提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.4 Orange / Hypnos Docket / SRFI 217）
  - [SRFI 217 公式仕様](https://srfi.schemers.org/srfi-217/srfi-217.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] `lib/core/iset.scm`（新規: 永続サイズ付き平衡二分探索木（Weight-Balanced Tree / split-join）ベース `<iset>` および SRFI 217 全 68 手続き実装、`;; §...` セクションコメント付き）
- [x] `lib/srfi/217.sld`（新規: `(srfi 217)` ライブラリ定義、68 シンボル export、`Traceability: docs/ref_r7rs_compliance.md` ヘッダ付き）
- [x] `tests/srfi/test_srfi_217.scm`（新規: SRFI 217 テストスイート、84/84 PASS across 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)（L401 の SRFI 217 ステータスを `×` → `◎` へ更新）

> **Note**: 純 `(scheme base)` の永続平衡木で符号付き任意精度整数を直接扱うため、`bitwise.scm` / `interpreter_large_libs.scm` / `eval.scm` の変更は原則不要（`mk/sources.mk` も必要時のみ）。

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1166-implement-srfi-217-integer-sets`

1. **永続サイズ付き平衡二分探索木（Adams Split/Join）設計（`lib/core/iset.scm`）**:
   - `define-record-type` で `<iset>`（`root`）および内部ノード `<iset-node>`（`key`, `size`, `left`, `right`）を定義する。
   - 符号付き整数・負数・多倍長整数をビット幅制約なしで安全に格納する。
   - `iset-size` は $O(1)$、検索・挿入・削除・最小/最大は $O(\log n)$、集合代数（`union`, `intersection`, `difference`, `xor`）および区間抽出（`isubset*`, `iset-*-interval`）は永続 `split` / `join` により $O(\log n)$〜$O(m \log(n/m + 1))$ で実装する。
   - セルフホスト制約を遵守する（2 引数 `+`/`*`、第一級プリミティブ参照回避、`let rec` 回避、純 `(scheme base)` 互換、`;; §...` セクションコメント付与）。

2. **SRFI 217 全手続き群の実装（`lib/core/iset.scm` & `lib/srfi/217.sld`）**:
   - Constructors: `iset`, `iset-unfold`, `make-range-iset`, `iset-copy`, `list->iset`, `list->iset!`
   - Predicates: `iset?`, `iset-contains?`, `iset-empty?`, `iset-disjoint?`, `iset=?`, `iset<?`, `iset>?`, `iset<=?`, `iset>=?`
   - Accessors: `iset-member`, `iset-min`, `iset-max`, `iset-size`
   - Updaters（pure & linear-update `!`）: `iset-adjoin`, `iset-adjoin!`, `iset-delete`, `iset-delete!`, `iset-delete-all`, `iset-delete-all!`, `iset-search`, `iset-search!`, `iset-delete-min`, `iset-delete-min!`, `iset-delete-max`, `iset-delete-max!`
   - Set theory: `iset-union`, `iset-union!`, `iset-intersection`, `iset-intersection!`, `iset-difference`, `iset-difference!`, `iset-xor`, `iset-xor!`
   - Intervals & subranges: `iset-open-interval`, `iset-closed-interval`, `iset-open-closed-interval`, `iset-closed-open-interval`, `isubset=`, `isubset<`, `isubset<=`, `isubset>`, `isubset>=`
   - Iteration, mapping & filtering: `iset-find`, `iset-count`, `iset-any?`, `iset-every?`, `iset-map`, `iset-for-each`, `iset-fold`, `iset-fold-right`, `iset-filter`, `iset-filter!`, `iset-remove`, `iset-remove!`, `iset-partition`, `iset-partition!`
   - Conversions: `iset->list`, `iset->generator`
   - Cursors: `iset-cursor`, `iset-cursor-next`, `iset-ref`, `end-of-iset?`
   - `lib/srfi/217.sld` に `Traceability: docs/ref_r7rs_compliance.md` ヘッダを明記する。

3. **テストスイート追加と全 4 実行モード検証（`tests/srfi/test_srfi_217.scm`）**:
   - コンストラクタ（負数・大規模範囲・`iset-unfold`）・述語・アクセサ・更新（`iset-search`・`iset-delete-min/max`）・集合代数・区間抽出（4 種の interval + 5 種の `isubset*`）・高階反復/分割（`iset-fold`/`iset-fold-right`/`iset-partition`）・`iset->generator`・カーソル走査を網羅する。
   - 検証モード: `bin/proteus`、`bin/proteus --no-jit`、`bin/proteus-vm`、`./build/proteus-modular --target=elf`。

4. **ドキュメント・品質ゲート**:
   - [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) L401 を `◎` / `(srfi 217)` へ更新する。
   - `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`build/verify_r7rs_traceability` を確認する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(srfi 217)` が 4 実行モード（`bin/proteus` / `bin/proteus --no-jit` / `bin/proteus-vm` / `./build/proteus-modular --target=elf`）で利用可能であること
- [x] `tests/srfi/test_srfi_217.scm` が全 4 実行モードで 100% PASS すること（84 passed, 0 failed × 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) の SRFI 217 ステータスが `◎` / `(srfi 217)` に更新されていること
- [x] `make verify_zero_gauche`、`make lint_sexpr`（550 files）、`make test_lint_sexpr`（27/27）が PASS すること（および `lib/srfi/217.sld` / `lib/core/iset.scm` のトレーサビリティ要件を満たすこと）

### 検証記録 / Verification Notes
- `bin/proteus tests/srfi/test_srfi_217.scm`: `84 passed, 0 failed` (`rc=0`)
- `bin/proteus --no-jit tests/srfi/test_srfi_217.scm`: `84 passed, 0 failed` (`rc=0`)
- `bin/proteus-vm tests/srfi/test_srfi_217.scm`: `84 passed, 0 failed` (`rc=0`)
- `./build/proteus-modular --target=elf -o build/test_srfi_217 tests/srfi/test_srfi_217.scm && ./build/test_srfi_217`: `84 passed, 0 failed` (`rc=0`)
- `make verify_zero_gauche` / `make lint_sexpr` (550 files) / `make test_lint_sexpr` (27/27): PASS
- `build/verify_r7rs_traceability`: `lib/srfi/217.sld` / `lib/core/iset.scm` ともエラー 0 件（既存の #1155〜#1162 由来 19 件は本 Issue 範囲外のため未変更）
- `./bootstrap.sh`: コンパイラ本体未変更のため未実行
