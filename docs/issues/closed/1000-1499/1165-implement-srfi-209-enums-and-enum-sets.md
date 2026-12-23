---
ID: 1165
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] SRFI 209 列挙型・列挙集合（Enums and Enum Sets）ライブラリの実装 (ID: 1165)

## 1. 概要 / Summary

R7RS-large Orange / Hypnos Docket 仕様である **SRFI 209（Enums and Enum Sets）** を実装する。
型安全なシンボリック列挙型（`make-enum-type`, `define-enum`, `enum-name`, `enum-ordinal`, `enum-value`）および効率的ビットマスク／整数集合基盤の列挙集合（`enum-set`, `define-enum-set-type`, 集合代数演算・SRFI 128 比較器連携）を提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.4 Orange / Hypnos Docket / SRFI 209）
  - [SRFI 209 公式仕様](https://srfi.schemers.org/srfi-209/srfi-209.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] `lib/core/enum.scm`（新規: `<enum-type>` / `<enum>` / `<enum-set>` レコード型および SRFI 209 全手続き実装、`;; §...` セクションコメント付き）
- [x] `lib/srfi/209.sld`（新規: `(srfi 209)` ライブラリ定義、`define-enum` / `define-enumeration` マクロ含む、公開 77 シンボル + 内部ヘルパ 4、`Traceability: docs/ref_r7rs_compliance.md` ヘッダ付き）
- [x] [`src/frontends/scheme/020_macro_expander.scm`](../../src/frontends/scheme/020_macro_expander.scm)（`expand-macros-in-forms-with-env` にトップレベルマクロ展開・`define-syntax` 登録・`begin` スプライシングを追加し、`define-enum` の AOT 展開を修正）
- [x] `tests/srfi/test_srfi_209.scm`（新規: SRFI 209 テストスイート、80/80 PASS across 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)（L399 の SRFI 209 ステータスを `×` → `◎` へ更新）

> **Note**: `(srfi 128)` の `make-comparator` を再利用し、列挙集合のビット配列は `(scheme base)` の `bytevector` 基盤で実装するため、`comparator.scm` / `bitwise.scm` / `interpreter_large_libs.scm` / `eval.scm` の変更は原則不要（`mk/sources.mk` も必要時のみ）。

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1165-implement-srfi-209-enums-and-enum-sets`

1. **レコード型とバイトベクタ・ビットセット設計（`lib/core/enum.scm`）**:
   - `define-record-type` で `<enum-type>`（`enum-vector`, `name-table`）、`<enum>`（`type`, `name`, `ordinal`, `value`）、`<enum-set>`（`type`, `bits` bytevector）を定義する。
   - `<enum-set>` は純 `(scheme base)` の `bytevector` ビット配列（1 バイト = 8 序数、任意サイズ対応・59-bit fixnum 上限非依存）で実装し、集合代数（`union`, `intersection`, `difference`, `xor`, `complement` および破壊的 `!` 版）を高速に処理する。
   - `make-enum-comparator` は `(srfi 128)` の `make-comparator` を再利用し、同一型検査・序数比較・ハッシュを提供する。
   - セルフホスト制約を遵守する（2 引数 `+`/`*`、第一級プリミティブ参照回避、`let rec` 回避、純 `(scheme base)` 互換、`;; §...` セクションコメント付与）。

2. **SRFI 209 全手続き・マクロ群の実装（`lib/core/enum.scm` & `lib/srfi/209.sld`）**:
   - Predicates: `enum-type?`, `enum?`, `enum-type-contains?`, `enum=?`, `enum<?`, `enum>?`, `enum<=?`, `enum>=?`
   - Enum type constructor & accessors: `make-enum-type`, `enum-type`, `enum-name`, `enum-ordinal`, `enum-value`, `enum-name->enum`, `enum-ordinal->enum`, `enum-name->ordinal`, `enum-name->value`, `enum-ordinal->name`, `enum-ordinal->value`
   - Enum type inspection: `enum-type-size`, `enum-min`, `enum-max`, `enum-type-enums`, `enum-type-names`, `enum-type-values`, `enum-next`, `enum-prev`
   - Comparator: `make-enum-comparator`
   - Enum set constructors: `enum-empty-set`, `enum-type->enum-set`, `enum-set`, `list->enum-set`, `enum-set-projection`, `enum-set-copy`, `make-enumeration`
   - Enum set predicates: `enum-set?`, `enum-set-contains?`, `enum-set-empty?`, `enum-set-disjoint?`, `enum-set=?`, `enum-set<?`, `enum-set>?`, `enum-set<=?`, `enum-set>=?`, `enum-set-subset?`, `enum-set-any?`, `enum-set-every?`
   - Enum set accessors & mutators: `enum-set-type`, `enum-set-size`, `enum-set->enum-list`, `enum-set->list`, `enum-set-map->list`, `enum-set-count`, `enum-set-filter`, `enum-set-filter!`, `enum-set-remove`, `enum-set-remove!`, `enum-set-for-each`, `enum-set-fold`, `enum-set-adjoin`, `enum-set-adjoin!`, `enum-set-delete`, `enum-set-delete!`, `enum-set-delete-all`, `enum-set-delete-all!`, `enum-set-union`, `enum-set-union!`, `enum-set-intersection`, `enum-set-intersection!`, `enum-set-difference`, `enum-set-difference!`, `enum-set-xor`, `enum-set-xor!`, `enum-set-complement`, `enum-set-complement!`
   - Syntax（`lib/srfi/209.sld`）: `define-enum`, `define-enum-set-type`（AOT 分割コンパイル時の展開先ヘルパも export）

3. **テストスイート追加と全 4 実行モード検証（`tests/srfi/test_srfi_209.scm`）**:
   - 列挙型生成（シンボルのみ / `(name value)` ペア混在）、序数・名前・値変換、`enum-next`/`enum-prev`、比較述語、SRFI 128 比較器連携、列挙集合の生成・集合代数（非破壊/破壊的）・写像/畳み込み/フィルタ・`enum-set-projection`、`define-enum` / `define-enum-set-type` マクロを網羅する。
   - 検証モード: `bin/proteus`、`bin/proteus --no-jit`、`bin/proteus-vm`、`./build/proteus-modular --target=elf`。

4. **ドキュメント・品質ゲート**:
   - [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) L399 を `◎` / `(srfi 209)` へ更新する。
   - `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`build/verify_r7rs_traceability` を確認する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(srfi 209)` が 4 実行モード（`bin/proteus` / `bin/proteus --no-jit` / `bin/proteus-vm` / `./build/proteus-modular --target=elf`）で利用可能であること
- [x] `tests/srfi/test_srfi_209.scm` が全 4 実行モードで 100% PASS すること（80 passed, 0 failed × 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) の SRFI 209 ステータスが `◎` / `(srfi 209)` に更新されていること
- [x] `make verify_zero_gauche`、`make lint_sexpr`（550 files）、`make test_lint_sexpr`（27/27）、`make check_scheme_no_diff`（0 diff lines）、`./bootstrap.sh`（`stage2 == stage3`）が PASS すること

### 検証記録 / Verification Notes
- `bin/proteus tests/srfi/test_srfi_209.scm`: `80 passed, 0 failed` (`rc=0`)
- `bin/proteus --no-jit tests/srfi/test_srfi_209.scm`: `80 passed, 0 failed` (`rc=0`)
- `bin/proteus-vm tests/srfi/test_srfi_209.scm`: `80 passed, 0 failed` (`rc=0`)
- `./build/proteus-modular --target=elf -o build/test_srfi_209 tests/srfi/test_srfi_209.scm && ./build/test_srfi_209`: `80 passed, 0 failed` (`rc=0`)
- `make verify_zero_gauche` / `make lint_sexpr` (550 files) / `make test_lint_sexpr` (27/27): PASS
- `make check_scheme_no_diff`: PASS (`0 diff lines across 2 Scheme suites`)
- `./bootstrap.sh`: PASS（全 14 モジュール・`proteus_kernel_stdlib`・ELF `stage2-modular == stage3-modular` SHA-256: `178d17d3d124c22b36207b7fc7dfce8bf689782dfcbe28cb6012bbea77dc4733`）
- `build/verify_r7rs_traceability`: `lib/srfi/209.sld` / `lib/core/enum.scm` ともエラー 0 件（既存の #1155〜#1162 由来 19 件は本 Issue 範囲外のため未変更）
