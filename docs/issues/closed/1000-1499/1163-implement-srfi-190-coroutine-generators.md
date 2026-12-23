---
ID: 1163
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] SRFI 190 コルーチンジェネレータ（coroutine-generator / define-coroutine-generator）の実装 (ID: 1163)

## 1. 概要 / Summary

現状部分サポート（`△`）となっている R7RS-large Orange / Hypnos Docket 仕様 **SRFI 190（Coroutine Generators）** を完全サポートする。
既存のファーストクラス継続 `call/cc` および SRFI 158 ジェネレータ基盤（[`lib/core/generator.scm`](../../lib/core/generator.scm)）を活用し、`coroutine-generator`、`define-coroutine-generator`、および衛生的な `yield` 構文を標準提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.4 Orange / Hypnos Docket / SRFI 190）
  - [SRFI 190 公式仕様](https://srfi.schemers.org/srfi-190/srfi-190.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] `lib/srfi/190.sld`（新規: `(srfi 190)` ライブラリ定義。`coroutine-generator`、`define-coroutine-generator`、`yield` および `%srfi190-make-coroutine-generator` を export）
- [x] [`lib/core/generator.scm`](../../lib/core/generator.scm)（既存 `make-coroutine-generator` を SSOT として無変更で再利用）
- [x] `tests/srfi/test_srfi_190.scm`（新規: SRFI 190 テストスイート、31/31 PASS across 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)（L396 の SRFI 190 ステータスを `△` → `◎` へ更新）

> **Note**: `.sld` の自動ロード経路（`(scheme base)` + `(srfi 158)`）で全実行モードへ供給できるため、原則として `src/driver/interpreter_large_libs.scm` や `lib/core/eval.scm` の変更は不要。

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1163-implement-srfi-190-coroutine-generators`

1. **明示的 `cons` セルによる `yield` 退避・復元と既存 `make-coroutine-generator` の統合（`lib/srfi/190.sld`）**:
   - `(scheme base)` と `(srfi 158)`（SSOT: [`lib/core/generator.scm`](../../lib/core/generator.scm) の `make-coroutine-generator`）を `import` する。
   - `*srfi190-yield-cell*`（`(cons #f '())`）と `yield` 手続き（未設定時は `error` を送出、設定時は `(y v)` を呼出）を定義する。
   - 補助手続き `%srfi190-make-coroutine-generator` で、各コルーチンごとの `my-yield-cell` と `*srfi190-yield-cell*` を呼出境界で明示的に退避・復元する。
   - 当初案の `make-parameter` / `parameterize` は、(a) `bin/proteus --no-jit` において `lib/core/eval.scm:3327` の `parameterize` が `dynamic-wind` の `before` サンクを no-op としており `yield` 再開時に復元されない点、(b) `bin/proteus` / `bin/proteus-vm` / AOT において `parameterize` と内部 `dynamic-wind` の二重ネスト + `call/cc` でセグメンテーションフォルトが発生する点から採用せず、明示的 `cons` セル方式とした（`eval.scm:3327` は本 Issue 範囲外として別件化を推奨）。

2. **構文マクロ `coroutine-generator` / `define-coroutine-generator` の実装（`lib/srfi/190.sld`）**:
   - `coroutine-generator`: `(coroutine-generator body1 body2 ...)` を `(%srfi190-make-coroutine-generator (lambda () body1 body2 ...))` へ展開する `syntax-rules` マクロ。
   - `define-coroutine-generator`: `(define-coroutine-generator (name . formals) body1 body2 ...)` およびカリー化形式 `((name . formals) . rest)` をサポートする `syntax-rules` マクロ。
   - AOT 分割コンパイル時の展開先シンボル解決のため、`%srfi190-make-coroutine-generator` 等の展開先ヘルパも `(srfi 190)` から `export` する。
   - セルフホスト制約（2 引数 `+`/`*`、プリミティブの第一級参照回避、`let rec` 回避、純粋 `(scheme base)` 互換）を遵守する。

3. **テストスイート追加と全実行モード検証（`tests/srfi/test_srfi_190.scm`）**:
   - 基本的な `coroutine-generator` / `yield`（空・単一・複数・終了後の `(eof-object)` 繰り返し返却）
   - `define-coroutine-generator`（引数あり・可変長引数・カリー化形式）
   - 無限ジェネレータ（`gtake` / `generator->list` との連携）
   - ネストしたコルーチンジェネレータおよび複数ジェネレータの交互呼び出し（`yield` 束縛の分離確認）
   - ヘルパ手続き内からの `yield` 呼び出し、`dynamic-wind` との併用
   - コルーチン外での `yield` 呼び出し時のエラー検証（`guard`）
   - 検証モード: `bin/proteus`、`bin/proteus --no-jit`、`bin/proteus-vm`、`./build/proteus-modular --target=elf`

4. **ドキュメント・品質ゲート**:
   - [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) L396 の SRFI 190 ステータスを `◎` / `(srfi 190)` に更新する。
   - `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr` 等の品質ゲートを実行する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(srfi 190)` の `coroutine-generator` / `define-coroutine-generator` / `yield` が 4 実行モード（`bin/proteus` / `bin/proteus --no-jit` / `bin/proteus-vm` / `./build/proteus-modular --target=elf`）で利用可能であること
- [x] `tests/srfi/test_srfi_190.scm`（基本・可変長/カリー化定義・無限生成・ネスト/交互呼出・ヘルパ内 `yield`・`dynamic-wind`・コルーチン外 `yield` エラー）が全 4 実行モードで 100% PASS すること（31 passed, 0 failed × 4 modes）
- [x] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) の SRFI 190 ステータスが `◎` / `(srfi 190)` に更新されていること
- [x] `make verify_zero_gauche`、`make lint_sexpr`（550 files）、`make test_lint_sexpr`（27/27）が PASS すること

### 検証記録 / Verification Notes
- `bin/proteus tests/srfi/test_srfi_190.scm`: `31 passed, 0 failed` (`rc=0`)
- `bin/proteus --no-jit tests/srfi/test_srfi_190.scm`: `31 passed, 0 failed` (`rc=0`)
- `bin/proteus-vm tests/srfi/test_srfi_190.scm`: `31 passed, 0 failed` (`rc=0`)
- `./build/proteus-modular --target=elf -o build/test_srfi_190 tests/srfi/test_srfi_190.scm && ./build/test_srfi_190`: `31 passed, 0 failed` (`rc=0`)
- `make verify_zero_gauche` / `make lint_sexpr` (550 files) / `make test_lint_sexpr` (27/27): PASS
- `make test_r7rs_traceability`: `lib/srfi/190.sld` は PASS（既存の #1155〜#1162 由来 19 件のヘッダ/セクションコメント不足は本 Issue 範囲外のため未変更）
- `./bootstrap.sh`: コンパイラ本体未変更のため未実行
