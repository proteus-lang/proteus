---
ID: 1214
種別: Bug
優先度: Medium
ステータス: Closed
完了日: 2026-12-23
ブランチ: fix/1214-align-engine-fallback-syntax-lists
---

# [BUG/SEC] CNG および eval_in_language 間の SRFI 89/188/212 フォールバック構文リスト不整合の修正 (ID: 1214)

## 1. 概要 / Summary
実行エンジン間の動的マクロ／フォールバック構文判定リストの登録漏れ 2 点に加え、調査で特定された CNG の `*cng-ssot-session-sticky*` 発火漏れおよび `case-a-r7rs-env-validate-mutability!` の不変環境ガード漏れを根本修正した。

1. `src/driver/compile_and_go.scm` L89 (`*cng-ssot-fallback-syms*`) に `lambda*`・`define*`（SRFI 89）を追加。
2. `src/driver/compile_and_go.scm` L1063 (`%cng-begin-has-top-def?`) および L1122 (`*cng-ssot-session-sticky*` 発火リスト) に `define*`・`define-syntax-parameter`・`splicing-let-syntax`・`splicing-letrec-syntax`・`alias` を追加。
3. `src/core/eval_in_language.scm` L4758 (`%case-a-expr-has-dynamic-macro?`) に `splicing-let-syntax`・`splicing-letrec-syntax`（SRFI 188）・`alias`（SRFI 212）を追加し、L4229 (`case-a-r7rs-env-validate-mutability!`) にも `define*`・`define-syntax-parameter`・`alias` を追加して不変環境バイパスを防止。

### 備考（本 Issue スコープ外の既存挙動）
- トップレベル `(define x 41) (alias y x) (set! y 99) (list x y)` は修正後 `unbound-variable y` を起こさず、`--mode=cng` と `--mode=eval` の双方で一致して `(41 99)` を返す（`lib/core/eval.scm` のトップレベル `set!` による `'%eval-alias` 非追跡は既存仕様／別課題）。
- `make test_compile_and_go_interp` の Group 5.1（`__hyg_x_0$2` vs `__hyg_x_1$2`）は既存テストの衛生 gensym カウンタ未リセットによる不一致。Group 1–4 + 新規 Group 6 は **66/66 PASS**。

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [compile_and_go.scm](../../../../src/driver/compile_and_go.scm)
- [x] [eval_in_language.scm](../../../../src/core/eval_in_language.scm)
- [x] [jit.scm](../../../../src/driver/jit.scm)（パリティ確認対象・変更不要）
- [x] [bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm)（パリティ確認対象・変更不要）
- [x] [test_compile_and_go_interp.scm](../../../../tests/compiler/test_compile_and_go_interp.scm)
- [x] [test_srfi_89.scm](../../../../tests/srfi/test_srfi_89.scm)（検証 PASS・変更不要）
- [x] [test_srfi_188.scm](../../../../tests/srfi/test_srfi_188.scm)（検証 PASS・変更不要）
- [x] [test_srfi_212.scm](../../../../tests/srfi/test_srfi_212.scm)（検証 PASS・変更不要）
- [x] `bin/proteus-boot` / `README.md` / `SECURITY.md` / `benchmarks/VERIFIED_MANIFEST.md` / `site/index.html`（`./bootstrap.sh` & `make sync_public_claims` 同期）

### 関連 Issue
- [1157-implement-srfi-188-splicing-let-syntax.md](1157-implement-srfi-188-splicing-let-syntax.md)（Closed）
- [1159-implement-srfi-212-identifier-aliasing.md](1159-implement-srfi-212-identifier-aliasing.md)（Closed）
- [1174-implement-srfi-89-optional-positional-and-named-parameters.md](1174-implement-srfi-89-optional-positional-and-named-parameters.md)（Closed）
- [1212-support-srfi-139-syntax-parameters-in-aot-and-engine-fallbacks.md](1212-support-srfi-139-syntax-parameters-in-aot-and-engine-fallbacks.md)（Closed）

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
コア 11 種の動的構文シンボル（`lambda*`, `define*`, `define-syntax`, `define-syntax-parameter`, `let-syntax`, `letrec-syntax`, `syntax-parameterize`, `splicing-let-syntax`, `splicing-letrec-syntax`, `alias`, `syntax-rules`）が 4 ファイル・5 箇所に重複定義されており、SRFI 89/139/188/212 の段階導入時に同期漏れが生じた。加えて `compile_and_go.scm` L1122 の `*cng-ssot-session-sticky*` 発火条件が不足していたため、SSOT フォールバックで導入されたトップレベル束縛が後続の CNG ネイティブ式から見えなくなっていた。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: 不要（恒久修正済み）。
* **恒久対策 (Permanent Fix)**:
  1. 全 5 箇所のフォールバック構文リストをコア 11 構文で完全一致させた。
  2. `compile_and_go.scm` の `*cng-ssot-session-sticky*` 発火リスト（L1122）および `%cng-begin-has-top-def?`（L1063）へ `define*`・`define-syntax-parameter`・`splicing-let-syntax`・`splicing-letrec-syntax`・`alias` を追加した。
  3. `eval_in_language.scm` の `case-a-r7rs-env-validate-mutability!`（L4229）へ `define*`・`define-syntax-parameter`・`alias` を追加し、不変環境ガードを統一した。
  4. `tests/compiler/test_compile_and_go_interp.scm` に Group 6 回帰テスト（コア 11 構文・`%cng-requires-ssot-fallback?`・ネスト式判定・`%cng-begin-has-top-def?`・不変環境拒否・sticky 発火検証）を追加した。

---

## 5. 実装内容 / Implementation Summary
Target Branch: `fix/1214-align-engine-fallback-syntax-lists`

1. `src/driver/compile_and_go.scm`:
   - `*cng-ssot-fallback-syms*` 先頭に `lambda*`, `define*` を追加。
   - `%cng-begin-has-top-def?` および `cng-eval-with-stats` の sticky 発火リストに `define*`, `define-syntax-parameter`, `splicing-let-syntax`, `splicing-letrec-syntax`, `alias` を追加。
2. `src/core/eval_in_language.scm`:
   - `case-a-r7rs-env-validate-mutability!` に `define*`, `define-syntax-parameter`, `alias` を追加。
   - `%case-a-expr-has-dynamic-macro?` に `splicing-let-syntax`, `splicing-letrec-syntax`, `alias` を追加。
3. `tests/compiler/test_compile_and_go_interp.scm`:
   - Group 6（`6.1`–`6.6b`、`cond-expand (gauche ...)` の `compnum?`/`ratnum?` 最小シム付き）を追加。
4. `./bootstrap.sh` ＆ `make sync_public_claims`:
   - Stage2 == Stage3 ビット完全一致を確認し、`bin/proteus-boot` SHA-256（`293ee2d7bb7c526b239b91fb535d92c140ef5c9a826a528079513ca5d87e1a6e`）を公開文書へ同期。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 全 5 箇所のフォールバック構文リストがコア 11 構文をすべて含むこと（Python 5 箇所監査 PASS）
- [x] `compile_and_go.scm` の sticky 発火条件（L1122）および `%cng-begin-has-top-def?`（L1063）を更新し、CNG 単体再現ケースで `unbound-variable` が解消（`define*` ⇒ `11`, `lambda*` ⇒ `15`, `splicing-let-syntax+set!` ⇒ `2`, `alias+set!` ⇒ `(41 99)` [`--mode=eval` と一致]）
- [x] `eval` ネスト式再現ケース（`alias+set!` ⇒ `(10 10)`, `splicing-let-syntax` ⇒ `11`, `splicing-letrec-syntax` ⇒ `12`）: **PASS**
- [x] `case-a-r7rs-env-validate-mutability!` が不変環境への `define*` / `define-syntax-parameter` / `alias` を拒否（Group 6.5a–c）: **PASS**
- [x] `test_compile_and_go_interp.scm` Groups 1–4 + Group 6（**66/66 PASS**）
- [x] `test_srfi_89.scm` (42/42)・`test_srfi_188.scm` (11/11)・`test_srfi_212.scm` (8/8)・`test_srfi_139.scm` (13/13) が VM / Tiered JIT / CNG（default & `-X frozen-modules=off`）/ AOT 全 5 経路で **PASS**
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability && bash .githooks/pre-commit`: **PASS**（552 file(s), 27 tests, 195 `.sld`, 84 `.scm`, residual `ulisp` 0 件）
- [x] `make -j4 jit cng vm && make test_r7rs_aot` (**923/923**, `14.53s`) `&& make test_fast`: **PASS**
- [x] `make check_scheme_no_diff`: **PASS**（0 diff lines）
- [x] `./bootstrap.sh`: **PASS**（14 モジュール + `proteus_kernel_stdlib (.s/.o)` + 最終 ELF `stage2-modular == stage3-modular`, SHA-256 `293ee2d7bb7c526b239b91fb535d92c140ef5c9a826a528079513ca5d87e1a6e`）
- [x] `python3 scripts/verify_pages_site.py && make verify_public_claims`: **PASS**
