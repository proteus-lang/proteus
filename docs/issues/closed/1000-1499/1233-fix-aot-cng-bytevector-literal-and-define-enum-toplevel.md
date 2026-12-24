---
ID: 1233
種別: Bug
優先度: Medium
ステータス: Closed
完了日: 2026-12-24
---

# [BUG/SEC] AOT/CNG における #u8(...) リテラル未対応および define-enum トップレベル展開失敗の修正 (ID: 1233)

## 1. 概要 / Summary
[Issue #1221](1221-extend-srfi-128-default-comparator-for-new-srfi-types.md) の検証中に発見された既存不具合。全 7 実行モード＋Portable C で実機再現調査した結果、AOT/CNG 経路およびインタプリタ／VM において以下 3 件の根本原因が確認・修正された。

1. **LIR コンパイラの `#u8(...)` バイトベクタリテラル未対応**: `src/lir/130_lir.scm` に `bytevector?` 分岐が存在せず、裸の `#u8(...)`・引用 `'#u8(...)`・ネスト引用 `'(#u8(1 2) #(#u8(3 4)))` が AOT ELF・Portable C および `proteus-cng --pure-aot`（ネスト引用）で失敗していた。
2. **SRFI 209 `define-enum` のトップレベル定義順序逆転**: `lib/srfi/209.sld` の `define-enum` マクロが型登録を裸の式として展開するため、`rewrite-top-level` による `define` 巻き上げ後に後続のトップレベル `(define cs1 (color-set red))` が登録より先に評価され、AOT ELF / `proteus-cng` で失敗（未捕捉例外時は CNG 側で `rc=-11`）していた。
3. **インタプリタ／VM のネスト `syntax-rules` 内 `%hyg-quote` 未伝播**: `lib/core/eval.scm` の `%eval-syntax-rules-expand` が外側マクロ展開で生成された `%hyg-quote` を認識せず、`(let () (define-enum ...) ...)` で内側マクロ展開時の型名シンボルが `(%eval-hyg-macro-ref ...)` へ化けていた。

### 再現環境 / Environment
- OS / Env: Linux x86-64 / `fix/1232` (`52bfce7`)
- Primary Files: `src/lir/130_lir.scm`, `lib/srfi/209.sld`, `lib/core/eval.scm`
- Reference: [1221-extend-srfi-128-default-comparator-for-new-srfi-types.md](1221-extend-srfi-128-default-comparator-for-new-srfi-types.md)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [130_lir.scm](../../../../src/lir/130_lir.scm) — **主修正**:
  - 末尾再帰ヘルパ `%lir-bytevector->list` を追加。
  - `lir-compile-expr` に `((bytevector? expr) (lir-compile-expr (list 'quote expr) si env tail?))` を追加。
  - `(eq? op 'quote)` に `((bytevector? datum) (lir-compile-expr (desugar-bytevector (%lir-bytevector->list datum)) si env #f))` を追加。
  - `can-emit-static-quoted-datum-depth?`（[helpers.scm](../../../../src/core/helpers.scm)）が既に `#f` を返すため、ネストされた `'(#u8(1 2) #(#u8(3 4)))` も再帰的に `cons` / `desugar-vector` / `desugar-bytevector` へ降下。
- [x] [209.sld](../../../../lib/srfi/209.sld) — **主修正**:
  - `define-enum` マクロの型登録式を `(define-values () (begin (%enum-register-type! 'type-name '(elem ...)) (values)))` へ変更。
  - `025_top_level.scm:expand-define-values` が一意名 `dummy_vals_N` を生成し、順序保持・複数 `define-enum` 衝突ゼロ・`let` 内部定義・`define-library` 互換をすべて達成。
- [x] [eval.scm](../../../../lib/core/eval.scm) — **主修正**:
  - `%eval-syntax-rules-expand` で `'quote` に加え `'%hyg-quote` も引用保護対象とし、`(let () (define-enum ...) ...)` で内側マクロの型名シンボルが `%eval-hyg-macro-ref` に置換される不具合を修正（Layer 1 のため `proteus-boot` 不変）。
- [x] [test_130_lir.scm](../../../../tests/passes/test_130_lir.scm) — Group 12（`#u8()`・`#u8(9)`・`'#u8(0 1 255)`・ネスト `'(#u8(1 2) #(#u8(3 4)))`）を追加。
- [x] [test_srfi_209.scm](../../../../tests/srfi/test_srfi_209.scm) — `define-enum` 直後のトップレベル `define`（複数定義・`let` 内部定義含む）を追加。
- [x] [test_srfi_228.scm](../../../../tests/srfi/test_srfi_228.scm) — `(bytevector 9)` を `#u8(9)` リテラルへ復元し、`define-enum` + トップレベル `define` 回帰ケースを追加。
- [x] [test_r7rs_aot_regressions.scm](../../../../tests/r7rs/test_r7rs_aot_regressions.scm) — Section 15 `#1233`（空・単一・複数・引用・ネスト・準引用 `#u8(...)` と `(eq? b b)` 同一性）を追加。
- [x] `bin/proteus-boot` および公開ハッシュ台帳 4 ファイル（`README.md`, `SECURITY.md`, `benchmarks/VERIFIED_MANIFEST.md`, `site/index.html`）

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis

### 不具合 A: `#u8(...)` バイトベクタリテラル未対応
1. [130_lir.scm](../../../../src/lir/130_lir.scm) の `lir-compile-expr` および `(eq? op 'quote)` に `vector?` 分岐はあるが `bytevector?` 分岐が欠落していた。
2. [compile_and_go.scm](../../../../src/driver/compile_and_go.scm) の `%cng-normalize-literals` は裸および直下の `'#u8(...)` のみを書き換えていたため、AOT ELF・Portable C・AArch64 および `--pure-aot` のネスト引用で破綻していた。

### 不具合 B: `define-enum` トップレベル展開失敗
1. [209.sld](../../../../lib/srfi/209.sld) の `define-enum` が型登録を裸の式で展開していたため、[025_top_level.scm](../../../../src/frontends/scheme/025_top_level.scm) の `rewrite-top-level` が後続 `(define cs1 (color-set red))` を `<defs>` へ巻き上げて先に評価し、`"define-enum: unregistered enum type"` が送出されていた。
2. `(define-values () (begin (%enum-register-type! ...) (values)))` へ変更することで、`expand-define-values` の一意名 `dummy_vals_N` により定義順実行と複数 `define-enum` 無衝突を両立。

### 不具合 C: インタプリタ／VM のネスト `syntax-rules` における `%hyg-quote` 未伝播
1. [eval.scm](../../../../lib/core/eval.scm) の `%eval-syntax-rules-expand` が `'quote` のみをチェックし、外側 `syntax-rules` が生成した `'%hyg-quote` を見逃していたため、`(let () (define-enum ...) ...)` 内の `'type-name` が `in-quote? = #f` で評価され、新規確保された `(%eval-hyg-macro-ref ...)` ペアになって `assq` が不一致となっていた。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: 撤廃済み（[test_srfi_228.scm](../../../../tests/srfi/test_srfi_228.scm) の `(bytevector 9)` を `#u8(9)` へ復元）。
* **恒久対策 (Permanent Fix)**: `130_lir.scm` の `bytevector?` リテラル SSOT 対応＋`lib/srfi/209.sld` の `(define-values () ...)` 登録化＋`lib/core/eval.scm` の `%hyg-quote` 伝播修正。

### セキュリティ・品質リスク評価
- **CWE-400 / スタック消費**: `%lir-bytevector->list` を末尾再帰実装とし、大きな `#u8(...)` リテラルでもスタック枯渇を防止。
- **CWE-20 / 値域不変条件**: `bytevector-u8-ref` は常に `0..255` の正確整数を返し、`%make-bytevector` / `bytevector-u8-set!` による境界内初期化を保証。
- **CWE-665（未初期化状態の参照）**: `define-enum` の型登録をトップレベル定義フェーズ内で後続 `define` より前に確定させ、未登録列挙型参照および CNG 未捕捉例外クラッシュを根本防止。
- **生成コード不変性**: `make check_scheme_no_diff` **0 diff** 維持。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1233-fix-aot-cng-u8-literal-and-define-enum`

1. `src/lir/130_lir.scm`: `%lir-bytevector->list` 追加および `lir-compile-expr` / `quote` への `bytevector?` 分岐追加。
2. `lib/srfi/209.sld`: `define-enum` 型登録の `(define-values () ...)` 化。
3. `lib/core/eval.scm`: `%eval-syntax-rules-expand` での `'%hyg-quote` 伝播修正。
4. 単体・回帰テスト拡充（`test_130_lir.scm`, `test_srfi_209.scm`, `test_srfi_228.scm`, `test_r7rs_aot_regressions.scm`）。
5. `./bootstrap.sh`・リビルド・`sync_public_claims`・全モード実機プローブ・全品質ゲート検証。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 全 7 モード（`proteus`, `--no-jit`, `proteus-vm`, `proteus-cng`, `-X frozen-modules=off`, `--pure-aot`, AOT ELF）で `#u8()`・`#u8(9)`・`'#u8(0 1 255)`・`'(#u8(1 2) #(#u8(3 4)))`・準引用 `#u8(...)`・`(equal? #u8(1 2 3) (bytevector 1 2 3))` および Portable C / AArch64 スモークが 100% PASS すること
- [x] `proteus`, `--no-jit`, `proteus-vm`, `proteus-cng`, `-X frozen-modules=off`, AOT ELF で `(define-enum ...)` 直後のトップレベル `(define ...)`・複数 `define-enum` 併用・`let` 内部定義が 100% PASS すること（`define-library` 経由のランタイム値参照は全 6 モード PASS、外部ライブラリからのマクロ再エクスポート呼出は既存の別課題）
- [x] `test_130_lir`・`test_passes`・`test_srfi_209`・`test_srfi_228`・`test_srfi_extended`・`test_r7rs_aot`（923/923 + Section 15）・`test_c` がすべて PASS すること
- [x] `check_scheme_no_diff`（0 diff）・`./bootstrap.sh`（`stage2-modular == stage3-modular`）・`verify_public_claims`・`verify_zero_gauche`・`lint_sexpr`・`test_lint_sexpr`・`test_r7rs_traceability`・`test_fast`・`test_verify_regression`・`verify_pages`・`bash .githooks/pre-commit` がすべて PASS すること

---

## 7. 検証結果 / Verification Results

### 7.1 3 段階ブートストラップ & 公開ハッシュ台帳
- `./bootstrap.sh`: **PASS**（`stage2-modular == stage3-modular`、全 14 モジュール + `proteus_kernel_stdlib (.s/.o)` + 最終 ELF ビット完全一致）
- `bin/proteus-boot`: SHA-256 `2810b42a514526eb8a40204ab18ca00bb14d4a490a706f8a2eb5c303bfe07c9a` / `10,868,128 B`
- `make sync_public_claims && make verify_public_claims`: **PASS**

### 7.2 実機プローブ（7 モード + Portable C + AArch64）
- `#u8()` / `#u8(9)` / `'#u8(0 1 255)` / `'(#u8(1 2) #(#u8(3 4)))` / `` `(#u8(5 6) ,#u8(7 8)) `` / `(equal? #u8(1 2 3) (bytevector 1 2 3))`: **全 7 モード PASS**
- `define-enum`（トップレベル `define` + 複数 `define-enum` + `let` 内部定義）: **`proteus`, `--no-jit`, `proteus-vm`, `proteus-cng`, `-X frozen-modules=off`, AOT ELF 6/6 PASS**
- `define-library` 内 `define-enum`: 5 インタプリタ／CNG 経路 **PASS**、AOT ELF はエクスポート済み値 `lib-default-mood` で **PASS**（外部 `.sld` エクスポートマクロ呼出は既存の別制約）
- Portable C（`./bin/proteus-boot --target=c` + `gcc -O2`）: `#u8(9)` + `'#u8(0 1 255)` + `'(#u8(1 2) #(#u8(3 4)))` **PASS**（`res=275`）
- AArch64（`./bin/proteus-boot --target=aarch64`）: **PASS**（`29,888 B`）

### 7.3 回帰テスト & 品質ゲート
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`: **PASS**（`659` ファイル、`27/27`、`196 .sld` + `84 .scm`）
- `make test_passes`: **PASS**（`test_all_passes` **`1091/1091`** [Pass 130 **`55/55`**]、`test_passes` **`159/159`**）
- `test_srfi_209`: **`84 passed, 0 failed`**（`proteus`, `--no-jit`, `proteus-vm`, `proteus-cng`, `-X frozen-modules=off`）
- `test_srfi_228`: **`81 passed, 0 failed`**（`proteus`, `--no-jit`, `proteus-vm`, `proteus-cng`, `-X frozen-modules=off`）
- `make test_srfi_extended`: **PASS**（21 SRFI × 6 経路 + AOT ELF）
- `make test_r7rs_aot`: **`923/923` PASS** + `test_r7rs_aot_regressions.scm` Section 15 `#1233` **PASS**
- `make test_c`: **`143/143` PASS**（GCC `-Werror` 警告ゼロ）
- `make check_scheme_no_diff`: **0 diff lines**（`baseline=52bfce7`）
- `make test_fast`: **PASS**（`verify_wasm_stubs_parity` 17 stubs + 10 slim passes、C99 `72/72`・`60/60`、`pure-scheme-runtime` `27/27`、in-memory pipeline `6/6`）
- `make test_verify_regression`: **`73/73` PASS**
- `make verify_pages`: **PASS**（3 HTML, 4 JS, 10 assets, playground manifest）
