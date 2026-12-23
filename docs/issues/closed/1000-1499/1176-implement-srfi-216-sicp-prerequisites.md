---
ID: 1176
種別: Feature
優先度: Low
ステータス: Closed
---

# [FEAT/ENH] SRFI 216 SICP 演習前提機能（runtime / parallel-execute / stream 等）の完全実装 (ID: 1176)

## 1. 概要 / Summary

現状部分サポート（`△`）となっている **SRFI 216（SICP Prerequisites）** を外部ライブラリ（`.sld` + 実装ファイル）として完全サポートする。
SICP（Structure and Interpretation of Computer Programs）演習で前提とされる `true`, `false`, `nil`, `the-empty-stream`, `stream-null?`, `cons-stream`, `runtime`, `random`, `parallel-execute`, `test-and-set!`, `amb` 等を、既存の `(scheme base)` / `(scheme lazy)` / `(scheme time)` / `(srfi 18)` / `(srfi 27)` と連携して `(srfi 216)` として整備する（コンパイラ・ランタイム本体の変更不要）。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../../ref_r7rs_compliance.md)（Section 2.5 実践的・基盤的 SRFI / SRFI 216）
  - [SRFI 216 公式仕様](https://srfi.schemers.org/srfi-216/srfi-216.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [`lib/core/sicp.scm`](../../../../lib/core/sicp.scm)（新規: `true`, `false`, `nil`, `the-empty-stream`, `stream-null?`, `runtime`, `random`, `parallel-execute`, `test-and-set!`, および `amb` 失敗継続スタック `*sicp-amb-fail-box*`, `%sicp-amb-push!`, `%sicp-amb-fail`、`;; §...` セクションコメント付き）
- [x] [`lib/srfi/216.sld`](../../../../lib/srfi/216.sld)（新規: `(srfi 216)` ライブラリ定義、`(scheme base)` / `(scheme lazy)` / `(scheme time)` / `(srfi 18)` / `(srfi 27)` を import、`cons-stream` および `amb`（呼出側 `call/cc` インライン展開）の `syntax-rules` マクロを定義、`Traceability: docs/ref_r7rs_compliance.md` ヘッダ付き）
- [x] [`tests/srfi/test_srfi_216.scm`](../../../../tests/srfi/test_srfi_216.scm)（新規: SRFI 216 包括テストスイート、35 アサーション）
- [x] [`docs/ref_r7rs_compliance.md`](../../ref_r7rs_compliance.md)（L443 の SRFI 216 ステータスを `△` → `◎` へ更新）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1176-implement-srfi-216-sicp-prerequisites`

1. **定数・ストリーム基本操作（`lib/core/sicp.scm`, `lib/srfi/216.sld`）**:
   - `true` (`#t`), `false` (`#f`), `nil` (`'()`), `the-empty-stream` (`'()`), `stream-null?` (`null?`) を定義・export する。
   - `cons-stream` を `(syntax-rules () ((cons-stream a b) (cons a (delay b))))` として定義し、遅延評価ストリームを構築できるようにする。

2. **時間計測・乱数（`lib/core/sicp.scm`）**:
   - `runtime`: `(scheme time)` の `current-jiffy` と `jiffies-per-second` を用い、単調非減少のマイクロ秒整数を返す（`(quotient (* (current-jiffy) 1000000) (jiffies-per-second))`）。
   - `random`: `(srfi 27)` の `random-integer` / `random-real` を用い、正の正確整数 `n` に対して `[0, n)` の整数、正の実数 `n` に対して `[0.0, n)` の不正確実数を返す。

3. **並行実行・アトミック操作（`lib/core/sicp.scm`）**:
   - `parallel-execute`: `(srfi 18)` の `make-thread` / `thread-start!` / `thread-join!` により全引数サンクをグリーンスレッドで並行実行し、全スレッドの完了を待機する。
   - `test-and-set!`: ライブラリ内共有ミューテックス `*sicp-tas-mutex*` で保護したクリティカルセクション内で `cell` の `car` を検査し、`#f` のときのみ `#t` を書き込んで `#f` を返し、既に真なら `#t` を返す。

4. **非決定性計算 `amb`（`lib/core/sicp.scm`, `lib/srfi/216.sld`）**:
   - `call/cc` ベースの失敗継続ボックス `*sicp-amb-fail-box*`（`cons` ボックスまたは `vector` で状態保持）と、ヘルパ `%sicp-amb-fail` / `%sicp-amb-try` を定義する。
   - `amb` を `syntax-rules` マクロとして定義し、引数なし `(amb)` は即座に失敗継続を呼び出し、複数選択肢 `(amb e1 e2 ...)` は左から順に試行しバックトラックする。選択肢枯渇時はエラーを送出する。

5. **セキュリティ・入力検証（CWE-20 / Fail-Closed）**:
   - `random`: 非実数または `<= 0` の引数に対してエラーを送出する。
   - `test-and-set!`: 非ペア引数に対してエラーを送出する。
   - `parallel-execute`: 非手続き引数に対してエラーを送出する。

6. **テスト・品質ゲート**:
   - `tests/srfi/test_srfi_216.scm` を追加し、定数（`true`, `false`, `nil`）、ストリーム遅延評価（`cons-stream`, `the-empty-stream`, `stream-null?`）、`runtime` 単調性、`random` 整数/実数範囲、`parallel-execute` 並行実行・完了待機、`test-and-set!` アトミック排他、`amb` 選択・バックトラック・枯渇エラー、および各入力検証エラーケースを検証する。
   - 全 4 実行モード（`bin/proteus`, `bin/proteus --no-jit`, `bin/proteus-vm`, `./build/proteus-modular --target=elf`）で 100% PASS を確認する。
   - `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `./build/verify_r7rs_traceability`（新規ファイル 0 エラー）を実行する（コンパイラ・コアランタイム非変更のため `./bootstrap.sh` は不要）。
   - [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) L443 の SRFI 216 ステータスを `◎` / `(srfi 216)` へ更新する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(srfi 216)`（`true`, `false`, `nil`, `the-empty-stream`, `stream-null?`, `cons-stream`, `runtime`, `random`, `parallel-execute`, `test-and-set!`, `amb`）が 4 実行モード（`bin/proteus` / `bin/proteus --no-jit` / `bin/proteus-vm` / `./build/proteus-modular --target=elf`）で正常動作すること
- [x] 入力検証エラー（`random` の非実数・0 以下、`test-and-set!` の非ペア、`parallel-execute` の非手続き、`amb` 枯渇）が Fail-Closed でエラー送出されること
- [x] `tests/srfi/test_srfi_216.scm` が全 4 実行モードで 100% PASS（35 passed, 0 failed）すること
- [x] [`docs/ref_r7rs_compliance.md`](../../ref_r7rs_compliance.md) L443 の SRFI 216 ステータスが `◎` / `(srfi 216)` に更新され、`make verify_zero_gauche`, `make lint_sexpr`（552 files）, `make test_lint_sexpr`（27/27）, `./build/verify_r7rs_traceability`（新規ファイル 0 エラー）が PASS すること

---

## 6. 検証結果 / Verification Results

- `tests/srfi/test_srfi_216.scm`:
  - `bin/proteus` (JIT): **35 passed, 0 failed**
  - `bin/proteus --no-jit`: **35 passed, 0 failed**
  - `bin/proteus-vm`: **35 passed, 0 failed**
  - `./build/proteus-modular --target=elf`: **35 passed, 0 failed**
- 品質ゲート:
  - `make verify_zero_gauche`: **PASS**
  - `make lint_sexpr`: **PASS** (552 files)
  - `make test_lint_sexpr`: **PASS** (27 tests)
  - `./build/verify_r7rs_traceability`: `lib/srfi/216.sld` / `lib/core/sicp.scm` とも **0 エラー**（既存の 19 エラーのみ）
- 実装上の設計メモ:
  - ライブラリ内手続きからの `call/cc` ではなく、`amb` の `syntax-rules` 展開内に `call-with-current-continuation` をインライン化し、失敗継続をリストスタック（`*sicp-amb-fail-box*` + `%sicp-amb-push!` / `%sicp-amb-fail`）で管理することで、全 4 実行モードでの完全なバックトラック動作を実現した。
