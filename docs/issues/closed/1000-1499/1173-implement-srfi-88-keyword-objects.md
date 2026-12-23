---
ID: 1173
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] SRFI 88 キーワードオブジェクト（Keyword Objects）の実装 (ID: 1173)

## 1. 概要 / Summary

実践的・基盤的 SRFI である **SRFI 88（Keyword objects）** を実装する。
自己評価型のキーワードオブジェクト（`foo:` 記法、`keyword?`, `keyword->string`, `string->keyword`）を S 式リーダー・プリンタ・フロントエンド脱糖・評価器および `(srfi 88)` ライブラリへ実装し、後続の SRFI 89（名前付き引数）の前提基盤を整備する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../../ref_r7rs_compliance.md)（Section 2.5 実践的・基盤的 SRFI / SRFI 88）
  - [SRFI 88 公式仕様](https://srfi.schemers.org/srfi-88/srfi-88.html)
  - 関連 Issue: [1174-implement-srfi-89-optional-positional-and-named-parameters.md](../../1174-implement-srfi-89-optional-positional-and-named-parameters.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [`lib/core/keyword.scm`](../../../../lib/core/keyword.scm)（新規: インターン付きディスジョイント 2 要素タグ付きベクタ `#(%proteus-keyword-tag str)` および `keyword?`, `keyword->string`, `string->keyword` 実装、遅延テーブル初期化ガード、`;; §...` セクションコメント付き）
- [x] [`lib/core/reader.scm`](../../../../lib/core/reader.scm)（長さ 2 以上の末尾 `:` 非エスケープトークン `foo:` を `string->keyword` で読み込む。単独 `:` および `|foo:|` はシンボルのまま維持）
- [x] [`lib/core/printer.scm`](../../../../lib/core/printer.scm)（`keyword?` を `write` / `write-simple` / `write-shared` で `<name>:`、`display` で `<name>` 出力）
- [x] [`lib/core/string.scm`](../../../../lib/core/string.scm)（L747 `(base: . "base:")` を `(|base:| . "base:")` にエスケープし、コアシンボル表での誤キーワード化・起動時クラッシュを防止）
- [x] [`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm)（`aot-stdlib-baked-library-name?` に `88` を追加、および `%import-prefix->string` で R7RS `(prefix <import-set> foo:)` 互換を維持）
- [x] [`src/frontends/scheme/020_macro_expander.scm`](../../../../src/frontends/scheme/020_macro_expander.scm)（AOT で自己評価キーワードリテラルおよび `quote` 内キーワードを `(string->keyword <name>)` へ降下；Stage 0 互換のためインラインタグ判定 `%mac-keyword-datum?` 使用）
- [x] [`lib/core/eval.scm`](../../../../lib/core/eval.scm) / [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm) / [`mk/sources.mk`](../../../../mk/sources.mk) / `src/driver/entries/{stdlib_kernel_entry,stdlib_kernel_gc_entry,stdlib_entry,stdlib_gc_entry,entry_core}.scm`（`keyword.scm` をコアライブラリへ組込み、`(srfi 88)` 登録および `environment` `(prefix ... foo:)` 互換を追加）
- [x] [`lib/srfi/88.sld`](../../../../lib/srfi/88.sld)（新規: `(srfi 88)` ライブラリ定義、`Traceability: docs/ref_r7rs_compliance.md` ヘッダ付き）
- [x] [`tests/srfi/test_srfi_88.scm`](../../../../tests/srfi/test_srfi_88.scm)（新規: SRFI 88 テストスイート、23 アサーション）
- [x] [`docs/ref_r7rs_compliance.md`](../../ref_r7rs_compliance.md)（L434 の SRFI 88 ステータスを `×` → `◎` へ更新）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1173-implement-srfi-88-keyword-objects`

1. **インターン付きディスジョイント `<keyword>` 型（`lib/core/keyword.scm`）**:
   - `define-record-type` で `<keyword>`（`name` 文字列保持）を定義し、`symbol?` / `string?` / `vector?` とディスジョイントにする。
   - `cons` ボックス化されたインターン表 `*proteus-keyword-table*` により `string->keyword` が同一名に対して `eq?` 同一のオブジェクトを返すよう保証する（`(eq? (string->keyword "foo") (string->keyword "foo"))` → `#t`）。
   - `keyword?`, `keyword->string`, `string->keyword` を定義し、`mk/sources.mk` のコア stdlib リスト（`reader.scm` より前）へ組み込む。

2. **S 式リーダー・プリンタ対応（`lib/core/reader.scm`, `lib/core/printer.scm`）**:
   - `reader.scm` の非エスケープ識別子トークン読込で、長さ > 1 かつ末尾文字が `#\:` のトークンを `(string->keyword (substring tok 0 (- len 1)))` として読む（単独 `:` や `|foo:|` エスケープシンボルは従来通りシンボル）。
   - `printer.scm` の `port-write-simple` / `%port-write-shared-val` / `display` 経路で `keyword?` を判定し、`write` は `<name>:`、`display` は `<name>` を出力する。

3. **自己評価リテラル・`quote`・`(srfi 88)` 登録（`030_desugar.scm`, `eval.scm`, `lib/srfi/88.sld`）**:
   - インタプリタ（`eval.scm`）および VM（`bytecode_compiler.scm`）では非ペア・非シンボルとして自然に自己評価させる。
   - AOT（`030_desugar.scm`）では式位置の `keyword?` リテラルおよび `quote` 内キーワードを `(string->keyword <name>)`（またはコンストラクタ合成）へ降下して実行時にインターン済みキーワードを復元する。
   - `lib/srfi/88.sld`（`Traceability: docs/ref_r7rs_compliance.md`）で `keyword?`, `keyword->string`, `string->keyword` を export する。

4. **ビルド・テスト・ブートストラップ品質ゲート**:
   - `make -j4 jit vm build/proteus-modular` で全バイナリを再ビルドする。
   - `tests/srfi/test_srfi_88.scm`（`keyword?`, `symbol?` 非重複, `keyword->string`, `string->keyword`, `eq?` インターン, 自己評価 `foo:`, `quote`, `read`/`write` ラウンドトリップ, 単独 `:` シンボル維持, `|foo:|` シンボル維持）を全 4 実行モードで検証する。
   - `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）, `make test_r7rs_aot`（既存 R7RS テスト無回帰）を実行する。
   - [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) L434 を `◎` / `(srfi 88)` へ更新する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(srfi 88)` およびキーワードリテラル自己評価・`read`/`write` ラウンドトリップが 4 実行モード（`bin/proteus` / `bin/proteus --no-jit` / `bin/proteus-vm` / `./build/proteus-modular --target=elf`）で正常動作すること
- [x] `tests/srfi/test_srfi_88.scm` が全 4 実行モードで 100% PASS（23 passed, 0 failed）し、既存 R7RS テスト（`make test_r7rs_aot` 923/923 PASS）および `prefix` import 互換テスト（`test_dynamic_import`, `test_eval_load_repl` 101/101, `test_srfi_{144,159,160,194,252}_import`）への回帰がないこと
- [x] [`docs/ref_r7rs_compliance.md`](../../ref_r7rs_compliance.md) の SRFI 88 ステータスが `◎` / `(srfi 88)` に更新され、`make verify_zero_gauche`, `make lint_sexpr`（551 files）, `make test_lint_sexpr`（27/27）, `make check_scheme_no_diff`（0 diff）, `./bootstrap.sh`（`stage2 == stage3` SHA-256: `865552be745dc061f150bce2c1dbe34992f228d77961dca2f677ec99e097321b`）が PASS すること

---

## 6. 検証結果 / Verification Results

- `tests/srfi/test_srfi_88.scm`:
  - `bin/proteus` (JIT): **23 passed, 0 failed**
  - `bin/proteus --no-jit`: **23 passed, 0 failed**
  - `bin/proteus-vm`: **23 passed, 0 failed**
  - `./build/proteus-modular --target=elf`: **23 passed, 0 failed**
- `prefix` import 互換検証:
  - `make test_dynamic_import`: **PASS** (4 modes + `.ubc` + security + AOT ELF)
  - `tests/r7rs/test_eval_load_repl.scm` (AOT): **101 passed, 0 failed** (`base:+`, `base:car` 含む)
  - `tests/srfi/test_srfi_252_import.scm` (JIT / AOT): **PASS**
  - `tests/srfi/test_srfi_{144,159,160,194}_import.scm` (JIT): **PASS**
- 品質ゲート:
  - `make verify_zero_gauche`: **PASS**
  - `make lint_sexpr`: **PASS** (551 files)
  - `make test_lint_sexpr`: **PASS** (27 tests)
  - `make check_scheme_no_diff`: **PASS** (0 diff lines)
  - `./build/verify_r7rs_traceability`: `lib/srfi/88.sld` / `lib/core/keyword.scm` とも **0 エラー**（既知の 19 エラーのみ）
  - `make test_r7rs_aot`: **923/923 PASS** (12.99s) + Issue #1064 Pure-AOT **PASS**
  - `./bootstrap.sh`: **PASS** (`stage2-modular == stage3-modular`, SHA-256: `865552be745dc061f150bce2c1dbe34992f228d77961dca2f677ec99e097321b`)
