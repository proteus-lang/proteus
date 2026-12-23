---
ID: 1172
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] SRFI 35 構造化例外コンディション型階層（Conditions）の実装 (ID: 1172)

## 1. 概要 / Summary

実践的・基盤的 SRFI である **SRFI 35（Conditions）** を実装する。
階層型および複合型の構造化コンディションオブジェクト（`make-condition-type`, `make-condition`, `make-compound-condition`, `extract-condition`, `define-condition-type`, `condition`, `&condition`, `&message`, `&serious`, `&error` 等）を提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.5 実践的・基盤的 SRFI / SRFI 35）
  - [SRFI 35 公式仕様](https://srfi.schemers.org/srfi-35/srfi-35.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] `lib/core/condition.scm`（新規: `<condition-type>` / `<condition>` / `<compound-condition>` レコード型、SRFI 35 全手続き・標準コンディション型群実装、`;; §...` セクションコメント付き）
- [x] `lib/srfi/35.sld`（新規: `(srfi 35)` ライブラリ定義、`define-condition-type` / `condition` マクロ含む、公開 18 シンボル + 内部ヘルパ 2、`Traceability: docs/ref_r7rs_compliance.md` ヘッダ付き）
- [x] `tests/srfi/test_srfi_35.scm`（新規: SRFI 35 テストスイート、34/34 PASS across 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)（L426 の SRFI 35 ステータスを `×` → `◎` へ更新）

> **Note**: R7RS `raise` / `guard` は任意のレコード型をそのまま送出・捕捉できるため、`lib/core/exception.scm` / `interpreter_large_libs.scm` / `eval.scm` の変更は原則不要（`mk/sources.mk` も必要時のみ）。

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1172-implement-srfi-35-exception-conditions`

1. **コンディション型階層・複合コンディション設計（`lib/core/condition.scm`）**:
   - `define-record-type` で `<condition-type>`（`id`, `parent`, `fields`, `all-fields`）、`<condition>`（`type`, `field-alist`）、`<compound-condition>`（`components` フラットリスト）を定義する。
   - `make-condition-type` は親型の `all-fields` を継承し、重複フィールド名があればエラーを送出する。
   - `make-condition`（および AOT 多引数安全用ヘルパ `%make-condition-alist`）は対象型の `all-fields` 充足を検証して単純コンディションを生成する。
   - `condition-has-type?` / `condition-ref` / `extract-condition` は単純・複合の両方に対し左から順に適合コンポーネントを探索し、サブタイプ関係（祖先連鎖）に従って判定・抽出する。
   - 標準コンディション型群（`&condition`, `&message` / `message-condition?` / `condition-message`, `&serious` / `serious-condition?`, `&error` / `error?`）を定義する。
   - セルフホスト制約を遵守する（2 引数 `+`/`*`、第一級プリミティブ参照回避、`let rec` 回避、純 `(scheme base)` 互換、`;; §...` セクションコメント付与）。

2. **構文マクロ `define-condition-type` / `condition` の実装（`lib/srfi/35.sld`）**:
   - `define-condition-type`: `(define-condition-type name supertype predicate (field accessor) ...)` を `make-condition-type` + 述語 + 各アクセサ（`extract-condition` 経由）へ展開する。
   - `condition`: `(condition (type (field expr) ...) ...)` を AOT 多引数安全な `%make-condition-alist` / `%make-compound-condition-list` 呼び出しへ展開する（展開先ヘルパも AOT 解決のため export）。
   - `lib/srfi/35.sld` に `Traceability: docs/ref_r7rs_compliance.md` ヘッダを明記する。

3. **テストスイート追加と全 4 実行モード検証（`tests/srfi/test_srfi_35.scm`）**:
   - 標準型階層（`&condition` < `&serious` < `&error`, `&message`）、`define-condition-type` による多段継承、複合コンディションの平坦化・優先順、`extract-condition`、`condition` 構文、R7RS `raise`/`guard` との連携、フィールド不足/重複エラーを網羅する。
   - 検証モード: `bin/proteus`、`bin/proteus --no-jit`、`bin/proteus-vm`、`./build/proteus-modular --target=elf`。

4. **ドキュメント・品質ゲート**:
   - [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) L426 を `◎` / `(srfi 35)` へ更新する。
   - `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`build/verify_r7rs_traceability` を確認する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(srfi 35)` が 4 実行モード（`bin/proteus` / `bin/proteus --no-jit` / `bin/proteus-vm` / `./build/proteus-modular --target=elf`）で利用可能であること
- [x] `tests/srfi/test_srfi_35.scm` が全 4 実行モードで 100% PASS すること（34 passed, 0 failed × 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) の SRFI 35 ステータスが `◎` / `(srfi 35)` に更新されていること
- [x] `make verify_zero_gauche`、`make lint_sexpr`（550 files）、`make test_lint_sexpr`（27/27）が PASS すること（および `lib/srfi/35.sld` / `lib/core/condition.scm` のトレーサビリティ要件を満たすこと）

### 検証記録 / Verification Notes
- `bin/proteus tests/srfi/test_srfi_35.scm`: `34 passed, 0 failed` (`rc=0`)
- `bin/proteus --no-jit tests/srfi/test_srfi_35.scm`: `34 passed, 0 failed` (`rc=0`)
- `bin/proteus-vm tests/srfi/test_srfi_35.scm`: `34 passed, 0 failed` (`rc=0`)
- `./build/proteus-modular --target=elf -o build/test_srfi_35 tests/srfi/test_srfi_35.scm && ./build/test_srfi_35`: `34 passed, 0 failed` (`rc=0`)
- `make verify_zero_gauche` / `make lint_sexpr` (550 files) / `make test_lint_sexpr` (27/27): PASS
- `build/verify_r7rs_traceability`: `lib/srfi/35.sld` / `lib/core/condition.scm` ともエラー 0 件（既存の #1155〜#1162 由来 19 件は本 Issue 範囲外のため未変更）
- `./bootstrap.sh`: コンパイラ本体未変更のため未実行
