---
ID: 1167
種別: Feature
優先度: Low
ステータス: Closed
---

# [FEAT/ENH] SRFI 222 複合オブジェクト（Compound Objects）ライブラリの実装 (ID: 1167)

## 1. 概要 / Summary

R7RS-large Orange / Hypnos Docket 仕様である **SRFI 222（Compound Objects）** を実装する。
複数のサブオブジェクトを集約・合成する複合オブジェクト型（`make-compound`, `compound?`, `compound-subobjects`, `compound-length`, `compound-ref`, `compound-map`, `compound-filter`, `compound-predicate`, `compound-access` 等）を提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.4 Orange / Hypnos Docket / SRFI 222）
  - [SRFI 222 公式仕様](https://srfi.schemers.org/srfi-222/srfi-222.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] `lib/core/compound.scm`（新規: `<compound>` ディスジョイントレコード型および SRFI 222 全 10 手続き実装、`;; §...` セクションコメント付き）
- [x] `lib/srfi/222.sld`（新規: `(srfi 222)` ライブラリ定義、10 シンボル export、`Traceability: docs/ref_r7rs_compliance.md` ヘッダ付き）
- [x] `tests/srfi/test_srfi_222.scm`（新規: SRFI 222 テストスイート、32/32 PASS across 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)（L402 の SRFI 222 ステータスを `×` → `◎` へ更新）

> **Note**: 純 `(scheme base)` の `.sld` + `(include "../core/compound.scm")` で全 4 実行モードから自動ロードできるため、`interpreter_large_libs.scm` / `eval.scm` の変更は原則不要（`mk/sources.mk` も必要時のみ）。

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1167-implement-srfi-222-compound-objects`

1. **レコード型と平坦化コンストラクタ設計（`lib/core/compound.scm`）**:
   - `define-record-type` でディスジョイントな `<compound>`（`subobjects` ベクタ保持）を定義する。
   - `make-compound` は引数中の既存 `<compound>` を平坦化し、`subobjects` が常に非 compound 要素のフラット配列である不変条件を維持する。
   - 非 compound オブジェクトを単一要素の複合オブジェクトとして扱う SRFI 222 規約を `compound-subobjects` / `compound-length` / `compound-ref` / `compound-map` / `compound-map->list` / `compound-filter` / `compound-predicate` / `compound-access` 全般で一貫実装する。
   - セルフホスト制約を遵守する（2 引数 `+`/`*`、第一級プリミティブ参照回避、`let rec` 回避、純 `(scheme base)` 互換、`;; §...` セクションコメント付与）。

2. **SRFI 222 公式全 10 手続きの実装（`lib/core/compound.scm` & `lib/srfi/222.sld`）**:
   - `make-compound`, `compound?`, `compound-subobjects`, `compound-length`, `compound-ref`, `compound-map`, `compound-map->list`, `compound-filter`, `compound-predicate`, `compound-access`
   - `lib/srfi/222.sld` に `Traceability: docs/ref_r7rs_compliance.md` ヘッダを明記する。

3. **テストスイート追加と全 4 実行モード検証（`tests/srfi/test_srfi_222.scm`）**:
   - 空・単一・複数・ネスト平坦化・非 compound 入力・境界エラー・`compound-map` のネスト平坦化・`compound-map->list`・`compound-filter`・`compound-predicate`・`compound-access`（ヒット/デフォルト返却/レコード型との組み合わせ）を網羅する。
   - 検証モード: `bin/proteus`、`bin/proteus --no-jit`、`bin/proteus-vm`、`./build/proteus-modular --target=elf`。

4. **ドキュメント・品質ゲート**:
   - [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) L402 を `◎` / `(srfi 222)` へ更新する。
   - `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`build/verify_r7rs_traceability` を確認する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(srfi 222)` が 4 実行モード（`bin/proteus` / `bin/proteus --no-jit` / `bin/proteus-vm` / `./build/proteus-modular --target=elf`）で利用可能であること
- [x] `tests/srfi/test_srfi_222.scm` が全 4 実行モードで 100% PASS すること（32 passed, 0 failed × 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) の SRFI 222 ステータスが `◎` / `(srfi 222)` に更新されていること
- [x] `make verify_zero_gauche`、`make lint_sexpr`（550 files）、`make test_lint_sexpr`（27/27）が PASS すること（および `lib/srfi/222.sld` / `lib/core/compound.scm` のトレーサビリティ要件を満たすこと）

### 検証記録 / Verification Notes
- `bin/proteus tests/srfi/test_srfi_222.scm`: `32 passed, 0 failed` (`rc=0`)
- `bin/proteus --no-jit tests/srfi/test_srfi_222.scm`: `32 passed, 0 failed` (`rc=0`)
- `bin/proteus-vm tests/srfi/test_srfi_222.scm`: `32 passed, 0 failed` (`rc=0`)
- `./build/proteus-modular --target=elf -o build/test_srfi_222 tests/srfi/test_srfi_222.scm && ./build/test_srfi_222`: `32 passed, 0 failed` (`rc=0`)
- `make verify_zero_gauche` / `make lint_sexpr` (550 files) / `make test_lint_sexpr` (27/27): PASS
- `build/verify_r7rs_traceability`: `lib/srfi/222.sld` / `lib/core/compound.scm` ともエラー 0 件（既存の #1155〜#1162 由来 19 件は本 Issue 範囲外のため未変更）
- `./bootstrap.sh`: コンパイラ本体未変更のため未実行
