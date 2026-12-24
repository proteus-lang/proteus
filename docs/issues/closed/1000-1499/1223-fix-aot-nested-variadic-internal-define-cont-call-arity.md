---
ID: 1223
種別: Bug
優先度: Medium
ステータス: Closed
完了日: 2026-12-24
---

# [BUG/SEC] AOT コンパイラのネスト内部可変長 define における %cont-call: アリティ不一致および %num-args 誤読破損の根本修正 (ID: 1223)

## 1. 概要 / Summary
[Issue #1174（SRFI 89）](1174-implement-srfi-89-optional-positional-and-named-parameters.md)のクローズ記録に記載されていた既存 AOT コンパイラ制限として、ネストした内部 `define` が可変長引数（例: `(define (outer x) (define (inner . args) args) (inner))`）となる場合に `%cont-call:` アリティ不一致でコンパイルに失敗する問題がある。

さらに `/polish-issue` 調査により、**同一の根本原因から発生する 2 種類の不具合**を実機確認した。

1. **コンパイル時クラッシュ（`Arity mismatch in %cont-call:`）**:
   内部可変長 `define`・内部 `case-lambda`・内部可変長/オプション/キーワード `define*` を脱糖後の合成仮引数長（通常 `8`）**以外**の引数個数で末尾呼出またはプレフィックス呼出すると、Pass 125（`lir-compile-cont-call`, [125_lir_continuation.scm](../../../../src/lir/125_lir_continuation.scm) L774）が `Arity mismatch in %cont-call:` を送出しビルド失敗する。
2. **サイレントデータ破損（Silent Data Corruption）**:
   脱糖後の合成仮引数長（`8`）と偶然一致する引数個数（例: `(inner 1 2 3 4 5 6 7 8)`）で呼出した場合、アリティチェックをすり抜けて `inner` が `outer` のスタックフレームへコンティファイされる。コンティファイ先には `%num-args` を更新する契約がないため、本体先頭の `(%num-args)` が**外包関数 `outer` の実引数数（`1`）を誤読**し、期待値 `(1 2 3 4 5 6 7 8)` に対して **`(1)`** を誤返却する（`HEAD` `4e7b1b9` で実機再現確認済み）。

### 再現手順 / Steps to Reproduce

```scheme
;; Case A: コンパイル時クラッシュ (0 引数 vs 合成 8 仮引数)
(define (outer x)
  (define (inner . args) args)
  (inner))

;; Case B: コンパイル時クラッシュ (ドット付き可変長, 3 引数 vs 合成 8 仮引数)
(define (outer x)
  (define (inner a . rest) (cons a rest))
  (inner x 2 3))

;; Case C: サイレントデータ破損 (8 引数 == 合成 8 仮引数 -> 期待 (1 2 3 4 5 6 7 8), 実際 (1))
(define (outer8 x)
  (define (inner . args) args)
  (inner 1 2 3 4 5 6 7 8))
```

1. 上記ケースを含む Scheme ソースを作成する。
2. `./bin/proteus build` で AOT コンパイルし実行する。
3. 修正前は Case A / B で `*** ERROR: unhandled exception: (error-object "Arity mismatch in %cont-call:" #<symbol>)`（終了コード `1`）が発生し、Case C ではコンパイル成功後に `(1)` が誤出力されていた。

### 再現環境 / Environment
- OS / Env: Linux x86-64 / `HEAD` `4e7b1b9`（元報告: `develop` `b49a8ff`）
- Primary Files: `src/frontends/scheme/040_analysis.scm`, `src/frontends/scheme/100_contify.scm`
- Related Reference: `src/frontends/scheme/028_desugar_bindings.scm`, `src/lir/125_lir_continuation.scm`, `src/lir/130_lir.scm`, `lib/core/opt_params.scm`
- Reference Issue: [1174-implement-srfi-89-optional-positional-and-named-parameters.md](1174-implement-srfi-89-optional-positional-and-named-parameters.md)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [040_analysis.scm](../../../../src/frontends/scheme/040_analysis.scm) — **主修正**: `contify-proper-symbol-list?` / `contify-bindings-shadow?` / `contify-formals-shadow?` / `contify-arities-match?`（`%cont-fun`/`%cont-call`/`lambda` シャドウイング修正版）を SSOT 配置し、`contifiable-binding?` に `(null? (cdddr val))`・`contify-proper-symbol-list?`・`(not (ast-contains-num-args? (caddr val)))`・`contify-arities-match?` ガードを追加
- [x] [100_contify.scm](../../../../src/frontends/scheme/100_contify.scm) — **主修正**: 移動した 3 ヘルパの重複定義を削除し、残り 3 箇所のコンティファイ判定（`contify-letrec-prefix-candidate`・`rule-contify-letrec` ピールプレフィックス分岐・`contify-mutual-group-reducible?`）に `contify-proper-symbol-list?`・`(not (ast-contains-num-args? ...))`・`contify-arities-match?` を網羅適用
- [x] [125_lir_continuation.scm](../../../../src/lir/125_lir_continuation.scm) — 参照のみ（L774 `Arity mismatch in %cont-call:` を Fail-Closed 不変条件アサーションとして維持、変更不要）
- [x] [110_closure_convert.scm](../../../../src/frontends/scheme/110_closure_convert.scm) & [124_lir_call_abi.scm](../../../../src/lir/124_lir_call_abi.scm) — 参照のみ（非コンティファイ可変長ローカル `letrec` は `%known-fn` / `%direct-call` / `%call-closure` 経由で `%rax` (`%num-args`) 設定・0/1/3/6/8 引数・再帰・TCO すべて正常動作確認済み、変更不要）
- [x] [opt_params.scm](../../../../lib/core/opt_params.scm) — 参照のみ（固定アリティ高速パス L264–L267 はゼロオーバーヘッド最適化として維持し、可変長・オプション・キーワード内部 `define*` の AOT 動作をテストで保証）
- [x] [test_040_analysis.scm](../../../../tests/passes/test_040_analysis.scm) — `contifiable-binding?` / `contify-arities-match?` 境界テスト追加（`24 passed`）
- [x] [test_100_contify.scm](../../../../tests/passes/test_100_contify.scm) & [test_contify.scm](../../../../tests/passes/test_contify.scm) — 単体回帰テスト追加（`34 passed` / `38 passed`）
- [x] [test_srfi_89.scm](../../../../tests/srfi/test_srfi_89.scm) — ネスト内部可変長・オプション・キーワード `define*` 末尾呼出回帰テスト追加（`46 passed, 0 failed`）
- [x] [test_r7rs_aot_regressions.scm](../../../../tests/r7rs/test_r7rs_aot_regressions.scm) — Section 11 `#1223` 追加（Case A/B/C、内部 `case-lambda`、再帰/相互再帰、プレフィックス呼出、複数束縛混在）
- [x] `bin/proteus-boot` および公開ハッシュ台帳 4 ファイル（`README.md`, `SECURITY.md`, `benchmarks/VERIFIED_MANIFEST.md`, `site/index.html`）を `./bootstrap.sh` + `make sync_public_claims` で同期

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis

### 3.1 脱糖・コンティファイ・LIR 間の契約違反

1. **Pass 028 による合成固定長 `lambda` への脱糖**（[028_desugar_bindings.scm](../../../../src/frontends/scheme/028_desugar_bindings.scm) L261 `desugar-case-lambda`, L313 `rule-desugar-case-lambda`, L317 `rule-desugar-rest-lambda`）:
   - 可変長 `(lambda args ...)` / `(lambda (a . rest) ...)` および `case-lambda` は、合成固定長（通常 **8 引数** `cl_p_0..cl_p_7`）の**真リスト `lambda`** に脱糖され、本体先頭で `(%num-args)` を参照して実引数個数を判定する。
2. **Pass 125 / Pass 130 における `%cont-fun` / `%cont-call` の ABI 契約**:
   - `lir-compile-cont-call`（[125_lir_continuation.scm](../../../../src/lir/125_lir_continuation.scm) L764–L774）は仮引数リスト長と実引数リスト長の一致（`(= num-args (length p-bindings))`）を必須とし、不一致時は `Arity mismatch in %cont-call:` で停止する。
   - `%cont-fun` / `%cont-call` は外包関数のスタックフレーム内ローカルブロックジャンプであるため、呼出し時に `%rax`（`%num-args`）を設定しない。Pass 130（[130_lir.scm](../../../../src/lir/130_lir.scm) L524 `uses-num-args?`, L539 `[rsp - 16]`）は外包関数のプロローグで一度だけ `%num-args` を `[rsp - 16]` に退避するため、コンティファイされた内部関数の `(%num-args)` は外包関数の引数個数を誤読する。
3. **Pass 040 / Pass 100 の 4 つのコンティファイ判定におけるガード欠落（修正前）**:

| 判定関数 / 分岐 | 場所 | `proper-symbol-list?` | `null? (cdddr val)` | `(not (ast-contains-num-args? ...))` | `contify-arities-match?` |
| --- | --- | :---: | :---: | :---: | :---: |
| `contifiable-binding?` | [040_analysis.scm](../../../../src/frontends/scheme/040_analysis.scm) L233 | 欠落 → 追加 | 欠落 → 追加 | 欠落 → 追加 | 欠落 → 追加 |
| `contify-letrec-prefix-candidate` | [100_contify.scm](../../../../src/frontends/scheme/100_contify.scm) L208 | 欠落 → 追加 | 欠落 → 追加 | 欠落 → 追加 | 欠落 → 追加 |
| `rule-contify-letrec` ピールプレフィックス分岐 | [100_contify.scm](../../../../src/frontends/scheme/100_contify.scm) L513–L520 | 欠落 → 追加 | 欠落 → 追加 | 欠落 → 追加 | 欠落 → 追加 |
| `contify-mutual-group-reducible?` | [100_contify.scm](../../../../src/frontends/scheme/100_contify.scm) L300 | あり | あり | 欠落 → 追加 | あり |

### 3.2 調査で判明し併せて修正した潜在バグ 2 点

1. **ロード順序制約**: `040_analysis.scm` は `100_contify.scm` より先にロードされる（[mk/sources.mk](../../../../mk/sources.mk) L113 < L126、[compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm) L109 < L123）。したがって、`contifiable-binding?` が利用する `contify-proper-symbol-list?` / `contify-bindings-shadow?` / `contify-arities-match?` を `040_analysis.scm` 側へ SSOT 移設し、`100_contify.scm` の重複定義を撤廃した。
2. **`contify-arities-match?` のシャドウイング・再帰バグ**:
   - `(%cont-fun ...)` 分岐および `(%cont-call ...)` 分岐を追加し、内側 `%cont-fun` の仮引数リスト `(var ...)` を誤って `var` の呼出式として検査する潜在バグを修正した。
   - `lambda` 分岐で `contify-formals-shadow?`（ドット仮引数対応）によるシャドウ判定を行い、非シャドウ時は `(cddr expr)` の各要素を走査するよう修正した。

---

## 4. 暫定対処と恒久対策 / Workaround, Permanent Fix & Security Analysis

* **暫定対処 (Workaround)**:
  - [opt_params.scm](../../../../lib/core/opt_params.scm) L264–L267 の固定アリティ高速パス（最適化としてそのまま維持）。
* **恒久対策 (Permanent Fix)**:
  - コンティファイ健全性不変条件（`contify-proper-symbol-list?`・単一本体 `(null? (cdddr val))`・`(not (ast-contains-num-args? ...))`・全呼出アリティ一致 `contify-arities-match?`）を全 4 判定点に SSOT 適用した。
  - 不変条件を満たさない束縛は `110_closure_convert.scm` + `124_lir_call_abi.scm` の標準呼出経路（`%num-args` を `%rax` に正確に設定）へ安全にフォールバックする。
  - `125_lir_continuation.scm` L774 の `Arity mismatch in %cont-call:` は Fail-Closed 内部不変条件チェックとして維持した。

### セキュリティ・品質リスク評価
- **CWE-704 / CWE-843 / CWE-682（不正引数個数読取によるサイレントデータ破損）**: 8 引数呼出時に外包関数の `%num-args` を誤読し後続引数を暗黙切り捨てするデータ整合性欠陥を根本解消。
- **CWE-20 / CWE-755（コンパイル時異常終了・Fail-Closed 不整合）**: 固定アリティ局所関数の意図的アリティ不一致呼出がコンパイル時クラッシュではなく R7RS 実行時エラー経路へ倒れるよう保護。
- **性能回帰・生成コード不変性**: `make check_scheme_no_diff` は **0 diff** を維持。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1223-fix-aot-nested-variadic-internal-define-arity`

1. `src/frontends/scheme/040_analysis.scm`: `ast-contains-num-args?` を上へ移動し、`contify-proper-symbol-list?`・`contify-bindings-shadow?`・`contify-formals-shadow?`・`contify-arities-match?` を SSOT 配置、`contifiable-binding?` を強化。
2. `src/frontends/scheme/100_contify.scm`: 重複ヘルパ 3 件を削除し、`contify-letrec-prefix-candidate`・`rule-contify-letrec` ピールプレフィックス分岐・`contify-mutual-group-reducible?` に健全性ガードを網羅適用。
3. `tests/passes/{test_040_analysis,test_100_contify,test_contify}.scm`: `%num-args` 含有（0/3/8 引数）、未脱糖ドット仮引数、固定アリティ不一致、プレフィックス、ピール、相互再帰、`%cont-fun` 内側シャドウイングの各テストを追加。
4. `tests/srfi/test_srfi_89.scm` & `tests/r7rs/test_r7rs_aot_regressions.scm`: ネスト内部可変長/オプション/キーワード `define*` および AOT ELF 回帰（Section 11 `#1223`）を追加。
5. `./bootstrap.sh`・`make -j4 jit cng vm`・`make sync_public_claims`・全品質ゲートを検証。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `(define (outer x) (define (inner . args) args) (inner))` が AOT ELF で `'()` を返すこと
- [x] `(define (outer x) (define (inner a . rest) (cons a rest)) (inner x 2 3))` が AOT ELF で `(x 2 3)` を返すこと
- [x] `(define (outer8 x) (define (inner . args) args) (inner 1 2 3 4 5 6 7 8))` が AOT ELF で `(1 2 3 4 5 6 7 8)` を返し、`%num-args` 誤読によるサイレント破損が発生しないこと
- [x] 内部 `case-lambda`・再帰/相互再帰可変長内部 `define`・プレフィックス呼出・内部可変長/オプション/キーワード `define*` が AOT ELF で正常動作すること
- [x] `make test_contify`（`38/38`）・`make test_passes`（`test_all_passes` 39 本 **`1070/1070`**, `test_040_analysis` `24/24`, `test_100_contify` `34/34`, Nanopass `159/159`）・`make test_srfi_extended`（21 本 × 6 経路 + AOT ELF、`test_srfi_89` **`46/46`**）・`make test_r7rs_aot`（**`923/923`** + Pure-AOT 回帰 Section 11 含む **PASS**）がすべて PASS すること
- [x] `make verify_zero_gauche`・`make lint_sexpr`（`659` ファイル）・`make test_lint_sexpr`（`27/27`）・`make test_r7rs_traceability`（196 `.sld` + 84 `.scm` **100% PASS**）・`make check_scheme_no_diff`（**0 diff**）がすべて PASS すること
- [x] `./bootstrap.sh`（`stage2-modular == stage3-modular`）・`make sync_public_claims` & `make verify_public_claims`・`make test_fast`・`make test_verify_regression`（`73/73`）・`make verify_pages`・`bash .githooks/pre-commit` がすべて PASS すること

---

## 7. 検証結果 / Verification Results
- **スタンドアロン AOT ELF 再現テスト（`./bin/proteus build`）**: `()` / `(10 2 3)` / `(1 2 3 4 5 6 7 8)` — **PASS**
- **単体テスト**:
  - `test_040_analysis`: **24 passed, 0 failed**
  - `test_100_contify`: **34 passed, 0 failed**
  - `test_contify`: **38 passed, 0 failed**
  - `test_all_passes` (39 1:1 Nanopass suites): **1070 passed, 0 failed**
  - `test_passes` (Pass 1–7): **159 passed, 0 failed**
- **SRFI / R7RS AOT 回帰**:
  - `test_srfi_89` (`proteus` / `proteus-vm`): **46 passed, 0 failed**
  - `test_srfi_extended` (21 SRFI suites × 6 interpreter modes + AOT ELF): **21/21 PASS**
  - `test_r7rs_aot`: **923/923 PASS** (`13.76s`) + Issue #1064 Pure-AOT Regression Suite (incl. `#1223` Section 11) **PASS**
- **3 段階ブートストラップ不動点**:
  - `./bootstrap.sh`: **PASS**（全 14 モジュール + `proteus_kernel_stdlib (.s/.o)` + 最終 ELF ビット完全一致、`stage2-modular == stage3-modular`）
  - `bin/proteus-boot`: SHA-256 `2f38cfb0dff579c9b7dc11af0303b831e43f76cc685d0ef51233b6de2dad63c6`, **`10,812,464 B`**
- **品質ゲート**:
  - `verify_zero_gauche` / `lint_sexpr` (`659` files) / `test_lint_sexpr` (`27/27`) / `test_r7rs_traceability` (`196 .sld` + `84 .scm`): **PASS**
  - `check_scheme_no_diff`: **0 diff lines** (`baseline=4e7b1b9`)
  - `sync_public_claims` / `verify_public_claims` / `test_fast` / `test_verify_regression` (`73/73`) / `verify_pages`: **PASS**
