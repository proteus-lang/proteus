---
ID: 1168
種別: Feature
優先度: Low
ステータス: Closed
---

# [FEAT/ENH] SRFI 223 汎用二分探索（Generalized Binary Search）ライブラリの実装 (ID: 1168)

## 1. 概要 / Summary

R7RS-large Orange / Hypnos Docket 仕様である **SRFI 223（Generalized Binary Search）** を実装する。
インデックス付き任意シーケンス（およびベクタ）に対する汎用二分探索手続き群（`bisect-left`, `bisect-right`, `vector-bisect-left`, `vector-bisect-right`）を提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.4 Orange / Hypnos Docket / SRFI 223）
  - [SRFI 223 公式仕様](https://srfi.schemers.org/srfi-223/srfi-223.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] `lib/core/bisect.scm`（新規: SRFI 223 公式全 4 手続き実装、`;; §...` セクションコメント付き）
- [x] `lib/srfi/223.sld`（新規: `(srfi 223)` ライブラリ定義、4 シンボル export、`Traceability: docs/ref_r7rs_compliance.md` ヘッダ付き）
- [x] `tests/srfi/test_srfi_223.scm`（新規: SRFI 223 テストスイート、29/29 PASS across 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)（L403 の SRFI 223 ステータスを `×` → `◎` へ更新）

> **Note**: 純 `(scheme base)` の `.sld` + `(include "../core/bisect.scm")` で全 4 実行モードから自動ロードできるため、`interpreter_large_libs.scm` / `eval.scm` の変更は原則不要（`mk/sources.mk` も必要時のみ）。

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1168-implement-srfi-223-generalized-binary-search`

1. **オーバーフロー安全な汎用二分探索設計（`lib/core/bisect.scm`）**:
   - 中点計算に `(+ lo (quotient (- hi lo) 2))` を採用し、正負・大規模整数区間でもオーバーフローしない $O(\log(\mathit{hi} - \mathit{lo}))$ 反復を実装する。
   - `bisect-left` `(a value less-than lo hi)`: 任意の単調写像 `a: Z -> T` に対し、`[lo, hi]` 内で `(less-than (a j) value)` が偽となる最小インデックスを返却する（負の `lo` / `hi` も許容、`lo > hi` はエラー）。
   - `bisect-right` `(a value less-than lo hi)`: `[lo, hi]` 内で `(less-than value (a j))` が真となる最小インデックスを返却する。
   - `vector-bisect-left` `(vec value less-than [lo [hi]])` / `vector-bisect-right` `(vec value less-than [lo [hi]])`: 既定 `lo = 0`、`hi = (vector-length vec)`、`0 <= lo <= hi <= (vector-length vec)` 境界検査、`vector-ref` を `lambda` ラップして `bisect-left` / `bisect-right` へ委譲する。
   - セルフホスト制約を遵守する（2 引数 `+`/`*`、第一級プリミティブ参照回避、`let rec` 回避、純 `(scheme base)` 互換、`;; §...` セクションコメント付与）。

2. **ライブラリ定義（`lib/srfi/223.sld`）**:
   - `bisect-left`, `bisect-right`, `vector-bisect-left`, `vector-bisect-right` の全 4 手続きを export し、`Traceability: docs/ref_r7rs_compliance.md` ヘッダを明記する。

3. **テストスイート追加と全 4 実行モード検証（`tests/srfi/test_srfi_223.scm`）**:
   - 空ベクタ・単一要素・重複要素（left/right 差）・範囲外（最小未満/最大超過）・サブレンジ `[lo, hi)`・負数区間での単調関数二分探索（平方根等）・カスタム比較述語（文字列 `string<?` 等）・境界エラー（`guard`）を網羅する。
   - 検証モード: `bin/proteus`、`bin/proteus --no-jit`、`bin/proteus-vm`、`./build/proteus-modular --target=elf`。

4. **ドキュメント・品質ゲート**:
   - [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) L403 を `◎` / `(srfi 223)` へ更新する。
   - `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`build/verify_r7rs_traceability` を確認する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(srfi 223)` が 4 実行モード（`bin/proteus` / `bin/proteus --no-jit` / `bin/proteus-vm` / `./build/proteus-modular --target=elf`）で利用可能であること
- [x] `tests/srfi/test_srfi_223.scm` が全 4 実行モードで 100% PASS すること（29 passed, 0 failed × 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) の SRFI 223 ステータスが `◎` / `(srfi 223)` に更新されていること
- [x] `make verify_zero_gauche`、`make lint_sexpr`（550 files）、`make test_lint_sexpr`（27/27）が PASS すること（および `lib/srfi/223.sld` / `lib/core/bisect.scm` のトレーサビリティ要件を満たすこと）

### 検証記録 / Verification Notes
- `bin/proteus tests/srfi/test_srfi_223.scm`: `29 passed, 0 failed` (`rc=0`)
- `bin/proteus --no-jit tests/srfi/test_srfi_223.scm`: `29 passed, 0 failed` (`rc=0`)
- `bin/proteus-vm tests/srfi/test_srfi_223.scm`: `29 passed, 0 failed` (`rc=0`)
- `./build/proteus-modular --target=elf -o build/test_srfi_223 tests/srfi/test_srfi_223.scm && ./build/test_srfi_223`: `29 passed, 0 failed` (`rc=0`)
- `make verify_zero_gauche` / `make lint_sexpr` (550 files) / `make test_lint_sexpr` (27/27): PASS
- `build/verify_r7rs_traceability`: `lib/srfi/223.sld` / `lib/core/bisect.scm` ともエラー 0 件（既存の #1155〜#1162 由来 19 件は本 Issue 範囲外のため未変更）
- `./bootstrap.sh`: コンパイラ本体未変更のため未実行
