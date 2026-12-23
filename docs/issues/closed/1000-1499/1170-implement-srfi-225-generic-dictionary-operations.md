---
ID: 1170
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] SRFI 225 汎用辞書インターフェース（Dictionaries）の実装 (ID: 1170)

## 1. 概要 / Summary

R7RS-large Orange / Hypnos Docket 仕様である **SRFI 225（Dictionaries）** を実装する。
ハッシュテーブル（SRFI 125）、不変マップ（SRFI 146）、連想リスト（alist）等の多様な辞書実装を統一 DTO（Dictionary Type Object / `dto`）経由で透過的に操作する汎用辞書プロトコル（`dict-ref`, `dict-set!`, `dict-adjoin`, `dict-delete`, `dict-map`, `dict-for-each` 等）を提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.4 Orange / Hypnos Docket / SRFI 225）
  - [SRFI 225 公式仕様](https://srfi.schemers.org/srfi-225/srfi-225.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] `lib/core/dictionary.scm`（新規: `<dto>` / `<dict-error>` レコード型、センチネルトークン方式 SRFI 225 汎用辞書プロトコル、組込み DTO 群実装、`;; §...` セクションコメント付き）
- [x] `lib/srfi/225.sld`（新規: `(srfi 225)` ライブラリ定義、42 シンボル export、`Traceability: docs/ref_r7rs_compliance.md` ヘッダ付き）
- [x] `tests/srfi/test_srfi_225.scm`（新規: SRFI 225 テストスイート、94/94 PASS across 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)（L405 の SRFI 225 ステータスを `×` → `◎` へ更新）

> **Note**: `lib/scheme/mapping.sld` が空 `(begin)` となっており `(srfi 146)` がインポート不可のため、`mapping-dto` は本 Issue 範囲外として除外し、alist 4 種・`hash-table-dto`・`fxmapping-dto` およびカスタム `make-dto` で検証済み。

> **Note**: 既存の `(srfi 125)` / `(srfi 128)` / `(srfi 146)` / `(srfi 224)` を import して合成するため、`hashtable.scm` / `mapping.scm` / `list.scm` / `interpreter_large_libs.scm` / `eval.scm` の変更は原則不要（`mk/sources.mk` も必要時のみ）。

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1170-implement-srfi-225-generic-dictionary-operations`

1. **DTO ディスパッチとデフォルト導出機構（`lib/core/dictionary.scm`）**:
   - `define-record-type` で `<dto>`（ディスパッチ連想テーブル保持）および `<dict-error>`（`dictionary-error?`）を定義する。
   - `make-dto` は `(proc impl ...)` の交互引数から DTO を生成し、最小限のプリミティブ（`dictionary?`, `dict-pure?`, `dict-find-update!`, `dict-size`, `dict-map`, `dict-for-each` 等）を登録するだけで残りの汎用手続き（`dict-ref`, `dict-ref/default`, `dict-set!`, `dict-adjoin!`, `dict-delete!`, `dict-delete-all!`, `dict-replace!`, `dict-intern!`, `dict-update!`, `dict-update/default!`, `dict-pop!`, `dict-filter`, `dict-remove`, `dict-count`, `dict-any`, `dict-every`, `dict-keys`, `dict-values`, `dict-entries`, `dict-fold`, `dict-map->list`, `dict->alist`, `dict->generator`, `dict=?` 等）が自動的に動作する設計とする。
   - セルフホスト制約を遵守する（2 引数 `+`/`*`、第一級プリミティブ参照回避、`let rec` 回避、純 `(scheme base)` + `(srfi 125)` / `(srfi 128)` / `(srfi 146)` / `(srfi 224)` 互換、`;; §...` セクションコメント付与）。

2. **組込み DTO 群の実装（`lib/core/dictionary.scm` & `lib/srfi/225.sld`）**:
   - Alist DTO: `make-alist-dto`, `eq-alist-dto`, `eqv-alist-dto`, `equal-alist-dto`（純粋辞書）
   - Hash-table DTO: `hash-table-dto`（`(srfi 125)` 可変ハッシュテーブル連携）
   - Mapping DTO: `mapping-dto`（`(srfi 146)` 永続順序付きマップ連携）
   - Fxmapping DTO: `fxmapping-dto`（`(srfi 224)` 永続整数マップ連携）
   - `lib/srfi/225.sld` に `Traceability: docs/ref_r7rs_compliance.md` ヘッダを明記する。

3. **テストスイート追加と全 4 実行モード検証（`tests/srfi/test_srfi_225.scm`）**:
   - 共通のポリモーフィック検証スイートを `equal-alist-dto` / `eq-alist-dto` / `hash-table-dto` / `mapping-dto` / `fxmapping-dto` の全バックエンドに対して実行し、検索・挿入/更新/削除・`dict-find-update!`・`dict-intern!`・`dict-pop!`・`dict-map`/`dict-filter`/`dict-fold`/`dict->generator`・`dict=?`・`dictionary-error?`・カスタム `make-dto` 拡張を網羅する。
   - 検証モード: `bin/proteus`、`bin/proteus --no-jit`、`bin/proteus-vm`、`./build/proteus-modular --target=elf`。

4. **ドキュメント・品質ゲート**:
   - [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) L405 を `◎` / `(srfi 225)` へ更新する。
   - `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`build/verify_r7rs_traceability` を確認する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(srfi 225)` が 4 実行モード（`bin/proteus` / `bin/proteus --no-jit` / `bin/proteus-vm` / `./build/proteus-modular --target=elf`）で利用可能であること
- [x] `tests/srfi/test_srfi_225.scm` が全 4 実行モードで 100% PASS すること（94 passed, 0 failed × 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) の SRFI 225 ステータスが `◎` / `(srfi 225)` に更新されていること
- [x] `make verify_zero_gauche`、`make lint_sexpr`（550 files）、`make test_lint_sexpr`（27/27）が PASS すること（および `lib/srfi/225.sld` / `lib/core/dictionary.scm` のトレーサビリティ要件を満たすこと）

### 検証記録 / Verification Notes
- `bin/proteus tests/srfi/test_srfi_225.scm`: `94 passed, 0 failed` (`rc=0`)
- `bin/proteus --no-jit tests/srfi/test_srfi_225.scm`: `94 passed, 0 failed` (`rc=0`)
- `bin/proteus-vm tests/srfi/test_srfi_225.scm`: `94 passed, 0 failed` (`rc=0`)
- `./build/proteus-modular --target=elf -o build/test_srfi_225 tests/srfi/test_srfi_225.scm && ./build/test_srfi_225`: `94 passed, 0 failed` (`rc=0`)
- `make verify_zero_gauche` / `make lint_sexpr` (550 files) / `make test_lint_sexpr` (27/27): PASS
- `build/verify_r7rs_traceability`: `lib/srfi/225.sld` / `lib/core/dictionary.scm` ともエラー 0 件（既存の #1155〜#1162 由来 19 件は本 Issue 範囲外のため未変更）
- `./bootstrap.sh`: コンパイラ本体未変更のため未実行
- 設計メモ: AOT で第一級手続き参照の `eq?` が `#f` になる制約を回避するため、センチネルトークン `*dto-id-sentinel*` によるシンボルキー識別を採用。また AOT 可変長 ABI の引数破損（6 超）を避けるため組込み DTO は `%make-dto-alist` 経由で構築。`lib/scheme/mapping.sld` の空 `(begin)` は別 Issue 対応を推奨。
