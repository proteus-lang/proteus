---
ID: 1174
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] SRFI 89 省略可能位置引数・名前付き引数構文（define* / lambda*）の実装 (ID: 1174)

## 1. 概要 / Summary

実践的・基盤的 SRFI である **SRFI 89（Optional positional and named parameters）** を実装する。
デフォルト値付き省略可能位置引数、キーワードによる名前付き引数（必須・省略可能）、およびレスト引数を柔軟に組み合わせられる `define*` と `lambda*` 構文を、SRFI 88 キーワードオブジェクト（[Issue #1173](1173-implement-srfi-88-keyword-objects.md)）と連携して提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../../ref_r7rs_compliance.md)（Section 2.5 実践的・基盤的 SRFI / SRFI 89）
  - [SRFI 89 公式仕様](https://srfi.schemers.org/srfi-89/srfi-89.html)
  - 前提 Issue: [1173-implement-srfi-88-keyword-objects.md](1173-implement-srfi-88-keyword-objects.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [`lib/core/opt_params.scm`](../../../../lib/core/opt_params.scm)（新規: SRFI 89 実行時引数パーサ `%srfi89-parse-args`, `%srfi89-absent?`、固定アリティ直接展開高速パス、および SSOT 展開器 `%srfi89-expand-lambda*`, `%srfi89-expand-define*`、`;; §...` セクションコメント付き）
- [x] [`lib/srfi/89.sld`](../../../../lib/srfi/89.sld)（新規: `(srfi 89)` ライブラリ定義、`export lambda* define*`、`Traceability: docs/ref_r7rs_compliance.md` ヘッダ付き）
- [x] [`mk/sources.mk`](../../../../mk/sources.mk) & `src/driver/entries/{stdlib_kernel_entry,stdlib_kernel_gc_entry,stdlib_entry,stdlib_gc_entry,entry_core}.scm`（`lib/core/keyword.scm` 直後に `lib/core/opt_params.scm` を追加）
- [x] [`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm)（`aot-stdlib-baked-library-name?` に `89` を追加）
- [x] [`src/frontends/scheme/020_macro_expander.scm`](../../../../src/frontends/scheme/020_macro_expander.scm)（`lambda*` / `define*` を `%srfi89-expand-lambda*` / `%srfi89-expand-define*` で展開して再帰的にマクロ展開）
- [x] [`lib/core/eval.scm`](../../../../lib/core/eval.scm)（`%srfi89-parse-args` / `%srfi89-absent?` を環境へ公開し、`lambda*` / `define*` を `'core-syntax` 登録して展開）
- [x] [`src/core/eval_in_language.scm`](../../../../src/core/eval_in_language.scm)（`%case-a-expr-has-dynamic-macro?` および `make-r7rs-core-anf-eval-backend` に `lambda*` / `define*` を追加し、`--no-jit` の Case-A 評価ブリッジ経由で正しくフォールバック）
- [x] [`src/driver/jit.scm`](../../../../src/driver/jit.scm)（`%ssot-uses-dynamic-macro-or-record?` および `%tiered-uses-dynamic-macro?` に `lambda*` / `define*` を追加）
- [x] [`src/vm/bytecode_compiler.scm`](../../../../src/vm/bytecode_compiler.scm)（`%vm-uses-dynamic-macro?` に `lambda*` / `define*` を追加）
- [x] [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm)（`(srfi 89)` を `%eval-register-library!` 登録）
- [x] [`tests/srfi/test_srfi_89.scm`](../../../../tests/srfi/test_srfi_89.scm)（新規: SRFI 89 包括テストスイート、42 アサーション）
- [x] [`docs/ref_r7rs_compliance.md`](../../ref_r7rs_compliance.md)（L435 の SRFI 89 ステータスを `×` → `◎` へ更新）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1174-implement-srfi-89-optional-positional-and-named-parameters`

1. **SRFI 89 構文解析・SSOT 展開器および実行時引数パーサ（`lib/core/opt_params.scm`）**:
   - **背景**: `syntax-rules` 単体では、ともに 2 要素リストである省略可能位置引数 `(var default)` と必須名前付き引数 `(kw: var)` を構文的に区別できない（`kw:` が SRFI 88 キーワードオブジェクトであるため）。そのため、`lib/core/opt_params.scm` に展開器（`%srfi89-expand-lambda*`, `%srfi89-expand-define*`）と実行時パーサ（`%srfi89-parse-args`, `%srfi89-absent?`）を SSOT として配置する。
   - **完全な形式パラメータ文法（SRFI 89）**:
     - `pos-first`: 必須位置引数 → 省略可能位置引数 → 名前付き引数（必須・省略可能混在可） → 任意の `. rest`
     - `named-first`: 名前付き引数（必須・省略可能混在可） → 必須位置引数 → 省略可能位置引数 → 任意の `. rest`
     - 単独シンボル（`(lambda* args ...)`）およびカリー化 `define*`（`(define* ((f x) (y 1)) ...)`）に対応
   - **未指定センチネル**: プライベートな `*srfi89-absent*`（ユニークなリスト/ベクタセル）を定義し、`#f` や `'()` が明示的に渡された場合と未指定の場合を `%srfi89-absent?` で厳密に区別する。
   - **6 引数 ABI 安全設計**: `%srfi89-parse-args` は Proteus AOT のレジスタ引数上限（6 引数）を超えない固定アリティ（例: `(args req-pos-count opt-pos-count named-specs rest?)` の 5 引数）で設計し、解析結果の束縛値リストまたはベクタを返す。
   - **遅延左から右評価**: デフォルト式は引数が未指定の場合のみ `let*` 連鎖により左から右へ遅延評価され、先行パラメータの束縛値を参照可能にする。

2. **コアライブラリ組込みと全 4 実行モード統合**:
   - `mk/sources.mk`（`PROTEUS_KERNEL_LIBS` / `INTERP_STD_CORE_LIBS`）および `src/driver/entries/{stdlib_kernel_entry,stdlib_kernel_gc_entry,stdlib_entry,stdlib_gc_entry,entry_core}.scm` で `lib/core/keyword.scm` 直後に `lib/core/opt_params.scm` を追加する。
   - `src/frontends/scheme/010_library.scm` の `aot-stdlib-baked-library-name?` に `89` を追加する。
   - `src/frontends/scheme/020_macro_expander.scm` で `lambda*` / `define*` を `%srfi89-expand-lambda*` / `%srfi89-expand-define*` へディスパッチし、展開結果を再帰的にマクロ展開する（`bin/proteus-boot` Stage 0 互換のためインライン判定や 2 引数 `+`/`*` 制約を厳守）。
   - `lib/core/eval.scm` で `%srfi89-parse-args` と `%srfi89-absent?` を環境に公開し、`lambda*` / `define*` を `'core-syntax` 登録して評価時に展開する。
   - `src/vm/bytecode_compiler.scm` の `%vm-uses-dynamic-macro?` に `lambda*` / `define*` を追加し、`src/driver/interpreter_large_libs.scm` で `(srfi 89)` を登録する。
   - `lib/srfi/89.sld`（`Traceability: docs/ref_r7rs_compliance.md`）で `lambda*`, `define*` を export する。

3. **セキュリティ・異常系バリデーション（CWE-20 / Fail-Closed）**:
   - **展開時（コンパイル時）検証**: 重複仮引数名、重複キーワード、非連続セクション順序（例: 必須位置引数 → 名前付き → 省略可能位置引数等の混在違反）、不正な名前付き引数仕様（先頭がキーワードでない、要素数が 2 または 3 以外、束縛名がシンボルでない）、不正な省略可能位置引数仕様を即座にエラー拒否する。
   - **実行時検証**: 必須位置引数不足、必須名前付き引数欠落、未知キーワード指定、同一キーワードの重複指定、キーワードの値欠落（末尾キーワード）、レスト引数非指定時の余剰位置引数に対して、曖昧な暗黙補完を行わず Fail-Closed でエラー送出する。

4. **テスト・品質ゲート・ブートストラップ**:
   - `tests/srfi/test_srfi_89.scm`（SRFI 64 ベースまたはアサーション集約型）を追加し、以下を網羅する:
     - 必須位置引数・省略可能位置引数・必須名前付き引数・省略可能名前付き引数・`. rest` の全組み合わせ（`pos-first` / `named-first`）
     - カリー化 `define*`、単独レスト `lambda*`
     - `#f` / `'()` 明示渡し時のデフォルト抑止、`let*` 遅延左から右デフォルト評価（副作用カウンタによる未評価確認）
     - キーワード順序の任意性、キーワードと位置引数の混在境界ケース
     - 全異常系（必須不足・未知キーワード・重複キーワード・値欠落・余剰引数・不正構文）のエラー捕捉検証
   - `make -j4 build/proteus-modular build/proteus_stdlib_gc.o jit vm` で全バイナリを再ビルドし、`tests/srfi/test_srfi_89.scm` を全 4 実行モード（`bin/proteus` / `bin/proteus --no-jit` / `bin/proteus-vm` / `./build/proteus-modular --target=elf`）で検証する。
   - `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make check_scheme_no_diff`, `make test_r7rs_aot`, `./build/verify_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）を実行する。
   - [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) L435 の SRFI 89 ステータスを `◎` / `(srfi 89)` へ更新する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(srfi 89)` の `lambda*` / `define*`（`pos-first` / `named-first`、必須・省略可能位置引数、必須・省略可能名前付き引数、`. rest`、カリー化 `define*`、遅延デフォルト評価、`#f`/`'()` 明示渡し保持）が 4 実行モード（`bin/proteus` / `bin/proteus --no-jit` / `bin/proteus-vm` / `./build/proteus-modular --target=elf`）で正常動作すること
- [x] 展開時・実行時の異常系バリデーション（必須引数不足・未知キーワード・重複キーワード・値欠落・余剰引数・重複仮引数・非連続セクション・不正構文）が Fail-Closed でエラー送出されること
- [x] `tests/srfi/test_srfi_89.scm` が全 4 実行モードで 100% PASS（42 passed, 0 failed）し、既存 R7RS テスト（`make test_r7rs_aot` 923/923 PASS）への回帰がないこと
- [x] [`docs/ref_r7rs_compliance.md`](../../ref_r7rs_compliance.md) L435 の SRFI 89 ステータスが `◎` / `(srfi 89)` に更新され、`make verify_zero_gauche`, `make lint_sexpr`（552 files）, `make test_lint_sexpr`（27/27）, `make check_scheme_no_diff`（0 diff）, `./build/verify_r7rs_traceability`（新規ファイル 0 エラー）, `./bootstrap.sh`（`stage2-modular == stage3-modular`, SHA-256: `1665214ca78de6570742ffbeae0250790c2ce674dfcd29ae89be029a84ad328e`）が PASS すること

---

## 6. 検証結果・既知事項 / Verification Results & Notes

- `tests/srfi/test_srfi_89.scm`:
  - `bin/proteus` (JIT): **42 passed, 0 failed**
  - `bin/proteus --no-jit`: **42 passed, 0 failed**
  - `bin/proteus-vm`: **42 passed, 0 failed**
  - `./build/proteus-modular --target=elf`: **42 passed, 0 failed**
- 品質ゲート:
  - `make verify_zero_gauche`: **PASS**
  - `make lint_sexpr`: **PASS** (552 files)
  - `make test_lint_sexpr`: **PASS** (27 tests)
  - `make check_scheme_no_diff`: **PASS** (0 diff lines, baseline=`a83b2a2`)
  - `./build/verify_r7rs_traceability`: `lib/srfi/89.sld` / `lib/core/opt_params.scm` とも **0 エラー**（既存の 19 エラーのみ）
  - `make test_r7rs_aot`: **923/923 PASS** (13.88s) + Issue #1064 Pure-AOT **PASS**
  - `./bootstrap.sh`: **PASS** (`stage2-modular == stage3-modular`, SHA-256: `1665214ca78de6570742ffbeae0250790c2ce674dfcd29ae89be029a84ad328e`)
- 既知の既存制限（SRFI 89 非起因）:
  - AOT において、ネストした内部 `define` が可変長引数（例: 素の Scheme の `(define (outer x) (define (inner . args) ...) (inner))`）となる場合に `%cont-call:` アリティ不一致が発生する既存の AOT 制限がある。`opt_params.scm` に固定アリティ高速パスを追加したことで、固定アリティの内部 `define*` は回避・解消済み。
  - AOT の固定アリティ直接/apply 呼び出しにおけるアリティ不一致トラップは `guard` で捕捉不可のため、異常系アリティ検証はオプション/キーワード付き手続き経由の `%srfi89-parse-args`（R7RS `error` 送出）で検証。
