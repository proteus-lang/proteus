---
ID: 1213
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-23
---

# [BUG/SEC] SRFI 88 キーワードオブジェクトの vector? 非ディスジョイント不具合の修正 (ID: 1213)

## 1. 概要 / Summary
`lib/core/keyword.scm` がキーワードを通常の 2 要素ベクタ `#(%proteus-keyword-tag "foo")` で表現しており、`vector?` から除外されていない。そのため `(vector? foo:)` が `#t` を返し、`vector-set!` でインターン済みキーワードが破壊できるほか、`lib/core/comparator.scm` でもベクタ型として分類される。SRFI 88 仕様および `docs/ref_r7rs_compliance.md` の「ディスジョイント型」記載と乖離している。

### 再現手順 / Steps to Reproduce
1. `./bin/proteus-vm -e '(import (srfi 88)) (display (list (keyword? foo:) (vector? foo:) (symbol? foo:) (eq? foo: (string->keyword "foo")))) (newline)'` を実行する。
2. 出力が `(#t #t #f #t)` となり、`vector?` が `#t` を返すことを確認する（`./bin/proteus` でも同様）。

### 再現環境 / Environment
- OS / Env: Linux x86-64 / `develop` (`b49a8ff`)
- File: `lib/core/keyword.scm`, `src/core/value_repr.scm`, `src/runtime/printer.scm`, `src/core/helpers.scm`, `src/frontends/scheme/020_macro_expander.scm`, `src/frontends/scheme/010_library.scm`, `src/frontends/scheme/026_desugar_constructors.scm`, `lib/core/eval.scm`, `src/vm/bytecode_compiler.scm`, `src/vm/ubc_cache.scm`, `src/vm/bytecode_vm.scm`, `src/driver/ucng_cache.scm`, `lib/core/vector.scm`, `lib/core/hashtable.scm`, `src/runtime/concurrency/boundary.scm`, `src/runtime/concurrency/channel.scm`

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [keyword.scm](../../../lib/core/keyword.scm)
- [x] [value_repr.scm](../../../src/core/value_repr.scm)
- [x] [printer.scm](../../../src/runtime/printer.scm)
- [x] [helpers.scm](../../../src/core/helpers.scm)（`builtin-library-name?` に `(srfi 88)` / `(srfi 89)` を追加）
- [x] [020_macro_expander.scm](../../../src/frontends/scheme/020_macro_expander.scm)
- [x] [010_library.scm](../../../src/frontends/scheme/010_library.scm)（`%import-prefix->string` および `builtin-library-name?`）
- [x] [026_desugar_constructors.scm](../../../src/frontends/scheme/026_desugar_constructors.scm)
- [x] [eval.scm](../../../lib/core/eval.scm)
- [x] [bytecode_compiler.scm](../../../src/vm/bytecode_compiler.scm)
- [x] [ubc_cache.scm](../../../src/vm/ubc_cache.scm)
- [x] [bytecode_vm.scm](../../../src/vm/bytecode_vm.scm)（`%vm-init-prim-procs!`, opcode 44 `VECTOR-REF`, 45 `VECTOR-SET!`, 59 `VECTOR-LENGTH`）
- [x] [ucng_cache.scm](../../../src/driver/ucng_cache.scm)（`%ucng-skip-baked-import?` で `(srfi 88)` / `(srfi 89)` を常時スキップ）
- [x] [vector.scm](../../../lib/core/vector.scm)
- [x] [hashtable.scm](../../../lib/core/hashtable.scm)
- [x] [boundary.scm](../../../src/runtime/concurrency/boundary.scm)
- [x] [channel.scm](../../../src/runtime/concurrency/channel.scm)
- [x] [test_srfi_88.scm](../../../tests/srfi/test_srfi_88.scm)
- [x] [ref_r7rs_compliance.md](../../ref_r7rs_compliance.md)（SRFI 88 エントリのテスト件数および #1213 参照を更新）

> **スコープ補足**:
> - [comparator.scm](../../../lib/core/comparator.scm) は `(vector? kw)` が `#f` になることでベクタ型ランク `7` への衝突が解消された。SRFI 88/209/222 専用の SRFI 128 型ランク・全順序拡張は [1221-extend-srfi-128-default-comparator-for-new-srfi-types.md](../../1221-extend-srfi-128-default-comparator-for-new-srfi-types.md) のスコープとする。
> - [predicates.scm](../../../lib/core/predicates.scm)、[equality.scm](../../../lib/core/equality.scm)、[129_lir_primitives.scm](../../../src/lir/129_lir_primitives.scm) はイミディエイトタグ方式の採用により変更不要（`check_scheme_no_diff` 0 diff を維持）。
> - `src/driver/compile_and_go.scm` の `%cng-r7rs-small-builtin-import?` は既存通り `(srfi 88)` / `(srfi 89)` を Whole-Module CNG 経路へ流す設計を維持（`helpers.scm` の `builtin-library-name?` 修正により `-X frozen-modules=off` でも 50/50 & 42/42 PASS を確認）。

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis

1. **ベクタ表現による非ディスジョイント性**:
   - `lib/core/keyword.scm` がキーワードをミュータブルな 2 要素ベクタ `#(%proteus-keyword-tag "foo")` として生成し、`src/lir/129_lir_primitives.scm` の `vector?` が 3-bit ポインタタグ `((val & 7) == 5)` のみで判定するため、`(vector? foo:)` が `#t` を返す。
2. **セキュリティ・完全性上の脅威 (CWE-843 / CWE-471)**:
   - **インターン済みキーワードの破壊**: `(vector-set! foo: 1 "bar")` や `(vector-set! foo: 0 'evil)` により、グローバルインターン表上のキーワードが書き換えられる。
   - **キーワード偽装 (Spoofing)**: ユーザー生成ベクタ `'#(%proteus-keyword-tag "foo")` が `(keyword? ...)` を `#t` で通過してしまう。
   - **入力/返却文字列エイリアシング**: `string->keyword` が引数文字列をコピーせず格納し、`keyword->string` も内部文字列参照を直接返すため、`string-set!` による事後改ざんでインターン整合性が壊れる。
   - **VM / `eval` におけるベクタ操作の型検査欠如**: `lib/core/eval.scm`（L1159–1161）および `src/vm/bytecode_vm.scm`（L530–532、opcode 44 `VECTOR-REF` / 45 `VECTOR-SET!` / 59 `VECTOR-LENGTH`）が `(vector? v)` を検査せず低レベル操作を呼んでいるため、非ベクタ即値（キーワード含む）が渡されると不正メモリアクセス（SIGSEGV / CWE-843）を起こす。
3. **ベクタ前提のコンパイラ・VM・キャッシュ実装**:
   - `src/frontends/scheme/020_macro_expander.scm`（`%mac-keyword-datum?`）および `src/frontends/scheme/010_library.scm`（`%import-prefix->string`）が `vector?` + `%proteus-keyword-tag` を直参照していた。
   - `src/frontends/scheme/026_desugar_constructors.scm`（`desugar-quasiquote-datum`）が準クォート内のキーワードを `(string->keyword ...)` へ降下していなかった。
   - `lib/core/eval.scm`（L3069）と `src/vm/bytecode_compiler.scm`（L1594）の自己評価リテラル判定、および `src/vm/bytecode_compiler.scm`（`%ubc-encode-datum` / `%ubc-decode-datum`）と `src/vm/ubc_cache.scm`（`%ubc-bw-encode-datum!` / `%ubc-br-decode-datum!`）の `.ubc` 定数プールシリアライザが `keyword?` を個別分岐していなかった。
4. **`-X frozen-modules=off` における空 `.sld` 再読込による SIGSEGV**:
   - `lib/srfi/88.sld` および `lib/srfi/89.sld` はランタイム常駐の空 `(begin)` スタブであるにもかかわらず、`builtin-library-name?`（`src/core/helpers.scm:2503` が `compiler_base_core.o` 側で優先、`src/frontends/scheme/010_library.scm:20` に重複定義）および `%ucng-skip-baked-import?`（`src/driver/ucng_cache.scm:1288`）に含まれていなかったため、`-X frozen-modules=off` 時に自己シャドーイング（未初期化 `0x0` スロット）を発生させて SIGSEGV していた。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix

* **暫定対処 (Workaround)**:
  - 呼び出し側で `(and (vector? x) (not (keyword? x)))` とガードする運用回避。ただし `vector-set!` による破壊や `'#(%proteus-keyword-tag "foo")` 偽装は防げないため不十分。
* **恒久対策 (Permanent Fix — 64-bit イミディエイトタグ方式 `0x0A`)**:
  - `repr:scheme-64bit-tagged` の未使用 8-bit イミディエイトタグ `10`（`0x0A`: 下位 3-bit = `2`、シンボル `2` と同じ非ヒープ即値バケットであり、文字 `14`・`#f` `47`・`()` `63`・`eof` `79`・`#t` `111` および全ヒープポインタ `{1, 3, 5, 7}` と完全衝突なし）を採用し、インターン済みキーワードを不変 64-bit 即値 `kw = (id << 8) | 10` で表現した。
  - **既存 LIR プリミティブのみによるブートストラップ安全な実装（新規 LIR 命令不要・`check_scheme_no_diff` 0 diff・GC 変更不要）**:
    - `(define (keyword? obj) (and (= (%ptr-tag obj) 2) (symbol? (%ptr-tag-add obj -8))))`
    - `(%id->keyword id)` = `(%ptr-tag-add (integer->symbol id) 8)`
    - `(%keyword->id kw)` = `(symbol->integer (%ptr-tag-add kw -8))`
  - `src/runtime/printer.scm` は Stage 0 ブートストラップ互換のため `:keyword-mask` (`255`) / `:keyword-tag` (`10`) リテラルで `#<keyword-ID>` を出力する。
  - `string->keyword` / `keyword->string` で防御的文字列コピー（`substring`）を行い、`string-set!` によるインターン表破壊（CWE-471）を根絶した。
  - `lib/core/eval.scm`、`src/vm/bytecode_vm.scm`（opcode 44 / 45 / 59 含む）、`lib/core/vector.scm` に `(vector? v)` 型ガードを追加した。AOT/CNG の低レベル LIR `vector-set!` / `vector-ref` / `vector-length` は `car`/`cdr` 同様チェックレスを維持し `check_scheme_no_diff` 0 diff とネイティブ性能を保護する。
  - `builtin-library-name?`（`src/core/helpers.scm`・`src/frontends/scheme/010_library.scm`）および `%ucng-skip-baked-import?`（`src/driver/ucng_cache.scm`）に `(srfi 88)` / `(srfi 89)` を追加し、`-X frozen-modules=off` でも全実行系で正常動作するようにした。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1213-make-srfi-88-keywords-disjoint-from-vectors`

1. `src/core/value_repr.scm` & `src/runtime/printer.scm` にキーワード即値タグ `0x0A` 定義・アクセサ・フォーマッタ・ランタイム定数を追加。
2. `lib/core/keyword.scm` を即値タグ `0x0A` ＋ 64 バケットハッシュ表 ＋ 倍増リサイズ名前ベクタ ＋ 防御的 `substring` コピー実装へ刷新。
3. `020_macro_expander.scm`, `010_library.scm`, `026_desugar_constructors.scm`, `helpers.scm` を更新。
4. `eval.scm`, `bytecode_compiler.scm`, `ubc_cache.scm`, `bytecode_vm.scm`（opcode 44/45/59 ガード含む）, `ucng_cache.scm` を更新。
5. `vector.scm`, `hashtable.scm`, `boundary.scm`, `channel.scm` を更新。
6. `tests/srfi/test_srfi_88.scm` を 23 → 50 チェックへ拡充。
7. 静的ゲート、`check_scheme_no_diff`、`./bootstrap.sh`、`make -j4 jit cng vm`、`make sync_public_claims`、`verify_public_claims.py --check`、`make verify_pages`、全実行系テスト、`test_r7rs_aot`、`test_passes`、`test_fast`、`.githooks/pre-commit` を検証。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `(keyword? foo:)` が `#t` かつ `(vector? foo:)` を含む全 R7RS 型述語（`symbol?` / `string?` / `pair?` / `boolean?` / `number?` / `char?` / `null?` / `bytevector?` / `procedure?` / `eof-object?`）が `#f` を返し、偽装ベクタ `'#(%proteus-keyword-tag "foo")` に対して `(keyword? ...)` が `#f` を返すこと
- [x] キーワードが 64-bit 即値タグ `0x0A` として不変であり、VM / Tiered / Eval での直接 `vector-set!` / `vector-ref` / `vector-length` および全実行系（VM / Tiered / Eval / CNG / AOT）での標準ライブラリ `vector-fill!` / `vector->list` / `vector-copy` がエラーを送出し、`string-set!` でもインターン済みキーワードが破壊できないこと（AOT/CNG 低レベル LIR `vector-*` は `car`/`cdr` 同様チェックレスを維持）
- [x] `tests/srfi/test_srfi_88.scm`（50/50）および `tests/srfi/test_srfi_89.scm`（42/42）が VM / Tiered / Eval / CNG（default & `-X frozen-modules=off`）/ AOT（default & `-X frozen-modules=off`）の全実行系で 100% PASS し、`.ubc` キャッシュ往復・比較器連携・準クォート内キーワードも PASS すること
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability check_scheme_no_diff`（0 diff）、`./bootstrap.sh`（`stage2 == stage3`）、`make sync_public_claims` / `python3 scripts/verify_public_claims.py --check` / `make verify_pages`、`make test_r7rs_aot` / `make test_passes` / `make test_fast` / `bash .githooks/pre-commit` がすべて PASS すること

---

## 7. 検証ログ / Verification Log (2026-12-23)
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability check_scheme_no_diff`: PASS（552 files balanced, 27/27, 195 `.sld` + 84 `.scm` 100% PASS, `check_scheme_no_diff`: 0 diff lines）
- `./bootstrap.sh`: PASS（全 14 モジュール・`proteus_kernel_stdlib (.s/.o)`・最終 ELF 完全一致 `stage2-modular == stage3-modular`, SHA-256 `399234cbda23eec2c7dde75d88a77094b6eaa945b915569652bf1de881452393`, `10,801,672 B`）
- `make -j4 jit cng vm && make sync_public_claims && python3 scripts/verify_public_claims.py --check && make verify_pages`: PASS
- `tests/srfi/test_srfi_88.scm`: **50/50 PASS**（VM / Tiered / Eval / CNG default & `-X frozen-modules=off` / AOT default & `-X frozen-modules=off`）
- `tests/srfi/test_srfi_89.scm`: **42/42 PASS**（VM / Tiered / Eval / CNG default & `-X frozen-modules=off` / AOT default & `-X frozen-modules=off`）
- 直接 `vector-set!`/`vector-ref`/`vector-length` 拒否ワンライナー（VM / Tiered / Eval）: `(#t #f #f #t err err err foo)`
- 標準ライブラリ `vector-fill!`/`vector->list`/`vector-copy` 拒否ワンライナー（CNG default & `-X frozen-modules=off`）: `(#t #f #f #t err err err foo)`
- SRFI 128 `default-comparator` 連携確認（VM）: `(#f #t #f #t)`
- `.ubc` バイナリキャッシュ往復確認（`--emit-ubc` / `--load-ubc`）: `(#t #f #t bar)`
- `make test_r7rs_aot`: **923/923 PASS**（13.71s）
- `make test_passes`: **PASS**（All 39 1:1 Nanopass Unit Tests + Nanopass Per-Pass 159/159）
- `make test_fast`: **PASS**
- `bash .githooks/pre-commit`: **PASS**
