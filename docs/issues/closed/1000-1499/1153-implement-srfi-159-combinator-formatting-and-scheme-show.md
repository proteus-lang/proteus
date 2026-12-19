---
ID: 1153
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] SRFI 159 / (scheme show) コンビネータ書式化出力エンジンの実装 (ID: 1153)

## 1. 概要 / Summary

R7RS-large Tangerine Edition 必須ライブラリである **SRFI 159 / `(scheme show)`** を実装し、公式仕様が定める **全 64 識別子**を **5 ペア・計 10 ライブラリ** として完全提供する。

| ライブラリ名 | エイリアス | エクスポート数 | 主な機能領域 |
| :--- | :--- | :---: | :--- |
| `(srfi 159 base)` | `(scheme show base)` | **40** | `show`, `each`, `each-in-list`, `fn`, `with`, `with!`, `forked`, `call-with-output`, `displayed`, `written`, `written-simply`, `pretty`, `pretty-simply`, `escaped`, `maybe-escaped`, `numeric*`, `padded*`, `trimmed*`, `fitted*`, `joined*`, `nl`, `fl`, `nothing`, `space-to`, `tab-to` |
| `(srfi 159 color)` | `(scheme show color)` | **10** | `as-red`, `as-blue`, `as-green`, `as-yellow`, `as-magenta`, `as-cyan`, `as-white`, `as-black`, `as-bold`, `as-underline`（ANSI SGR エスケープ） |
| `(srfi 159 columnar)` | `(scheme show columnar)` | **12** | `columnar`, `tabular`, `show-columns`, `wrapped`, `wrapped/list`, `wrapped/char`, `justified`, `from-file`, `line-numbers`, `call-with-output-generator`, `call-with-output-generators`, `string->line-generator` |
| `(srfi 159 unicode)` | `(scheme show unicode)` | **2** | `as-unicode`, `unicode-terminal-width` |
| `(srfi 159)` | `(scheme show)` | **64** | 上記 4 サブライブラリ全 64 識別子の再エクスポート |

*(注: SRFI 159 正典仕様では `pretty` / `pretty-simply` は `base` サブライブラリに含まれており、独立した `(srfi 159 pretty)` サブライブラリは存在しない。独立 `pretty` モジュールは後継の SRFI 166 / Issue #1161 側の構成である。)*

### 既存コードベースにおける重要設計制約と解決方針
1. **マクロ `fn` / `with` / `with!` の自己完結展開（AOT・`(only ...)`・動的評価完全両立）**:
   - `lib/core/show.scm` が扱うモナディック状態レコード `#(proteus-show-state alist)` 内部に `%show-each`・`%show-with`・`%show-set!` ディスパッチ手続きを保持させ、`fn`・`with`・`with!` の `syntax-rules` 展開結果が `(scheme base)` プリミティブ（`lambda`, `let`, `assq`, `cdr`, `cons`, `vector-ref`, `list`, `quote`）のみを参照するよう設計する。
   - これにより、`lib/core/show.scm` 側の非公開ヘルパ名にマクロ展開が依存せず、AOT（`010_library.scm` によるライブラリ別名・名前マングリング、`only`/`prefix` 修飾）および [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm) の `%eval-exported-macro` 登録（`bin/proteus`, `--no-jit`, `--mode=eval`, `bin/proteus-vm`, `bin/proteus-cng`）のすべてで統一的に動作する。
2. **AOT 推移的構文再エクスポート（[`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm)）**:
   - 現行 [`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm)（647〜674 行目）は、自身の `body` 内に直接 `define-syntax` がある名前だけを `syntax-names` として値エイリアス生成から除外しており、`(srfi 159)` や `(scheme show)` のように `(import (srfi 159 base)) (begin)` でマクロ（`fn`, `with`, `with!`）を再エクスポートするライブラリに対し不正な `(define fn fn)` を生成する制約がある。
   - 本 Issue で `010_library.scm` のライブラリ別名テーブルにエクスポートされた構文シンボル追跡（インポート側・再エクスポート側双方で構文を値エイリアス対象から除外）を追加し、[`tests/passes/test_010_library.scm`](../../../../tests/passes/test_010_library.scm) に単体テストを設けて検証する。
3. **重複インクルード回避 ＆ SRFI 166 拡張性**:
   - 既存の検証済み `.sld` パターンに従い、`(srfi 159 base)` のみが `../../core/show.scm` を `include` し、`color` / `columnar` / `unicode` は最小共通コア（`lib/core/show_color.scm`, `lib/core/show_columnar.scm`, `lib/core/show_unicode.scm`）または `(srfi 159 base)` 上に構築、親・`scheme show` 系 `.sld` は再エクスポートで構成する（`(scheme inexact)` 等の重複 `include` によるシンボル衝突を発生させない）。
   - 状態環境モナドは任意のカスタム状態変数シンボルを格納できる連想リスト基盤とし、将来の [Issue #1161 (SRFI 166)](../../1161-implement-srfi-166-monadic-combinator-formatting.md) から再利用可能にする。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../../../ref_r7rs_compliance.md)（Section 2.2 Tangerine Edition / SRFI 159）
  - [SRFI 159 公式仕様](https://srfi.schemers.org/srfi-159/srfi-159.html)
- 関連 Issue:
  - [Issue #1161 (SRFI 166 モナディック・コンビネータ書式化出力)](../../1161-implement-srfi-166-monadic-combinator-formatting.md)
  - [Issue #704 (SRFI 158 ジェネレータ・アキュムレータ)](../0500-0999/704-implement-srfi-158-generators-and-accumulators.md)
  - [Issue #1152 (SRFI 144 / `(scheme flonum)`)](1152-implement-srfi-144-flonums-and-scheme-flonum.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規作成
- [x] `lib/core/show.scm`, `lib/core/show_color.scm`, `lib/core/show_columnar.scm`, `lib/core/show_unicode.scm`（SRFI 159 全 64 識別子および内部状態モナド・ANSI SGR・列/折り返し/ジェネレータ・CJK 幅テーブル実装。`verify_r7rs_traceability` 監査用の `;; §6.13` セクションコメント付与）
- [x] `lib/srfi/159.sld`, `lib/srfi/159/base.sld`, `lib/srfi/159/color.sld`, `lib/srfi/159/columnar.sld`, `lib/srfi/159/unicode.sld`（各 `;;; Traceability: docs/ref_r7rs_compliance.md` ヘッダ付き）
- [x] `lib/scheme/show.sld`, `lib/scheme/show/base.sld`, `lib/scheme/show/color.sld`, `lib/scheme/show/columnar.sld`, `lib/scheme/show/unicode.sld`
- [x] `tests/srfi/test_srfi_159.scm`（SRFI 64 ベース網羅テスト：全 64 識別子・状態モナド・数値/列/折り返し/Unicode/ANSI カラー・Gauche 参考値比較・CWE-20/22/400/674 検証）
- [x] `tests/srfi/test_srfi_159_import.scm`（AOT ELF `--target=elf`・`bin/proteus`・`--no-jit`・`--mode=eval`・`bin/proteus-vm`・`bin/proteus-cng` 全実行モードでの `(import (srfi 159))` / `(import (scheme show))` / サブライブラリ導入・`fn` / `with` / `with!` マクロ動作検証）

### 更新対象
- [x] [`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm)（推移的構文再エクスポート時の値エイリアス抑止対応）
- [x] [`tests/passes/test_010_library.scm`](../../../../tests/passes/test_010_library.scm)（再エクスポートされた構文シンボルに対する回帰ユニットテスト追加）
- [x] [`mk/sources.mk`](../../../../mk/sources.mk)（`PROTEUS_LARGE_LIBS` へ `lib/core/show*.scm` 4 ファイルを追加）
- [x] [`mk/build.mk`](../../../../mk/build.mk)（`build/proteus_jit_combined.scm` および `build/proteus_vm_combined.scm` 依存へ `lib/core/show*.scm` 4 ファイルを追加）
- [x] [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm)（`%build-srfi-159-*-bindings` 構築および 10 ライブラリすべての `%eval-register-library!` 登録、`fn`/`with`/`with!` の `%eval-exported-macro` 登録）
- [x] [`Makefile`](../../../../Makefile)（`.PHONY` へ `test_srfi_159` を追加）
- [x] [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk)（`test_srfi_159` ターゲット新設：AOT stdlib + 5 インタプリタモード + AOT ELF `--target=elf`）
- [x] [`mk/test_suites.mk`](../../../../mk/test_suites.mk)（`TEST_PARALLEL_TARGETS` へ `test_srfi_159` を追加）
- [x] [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)（`lint_sexpr` 対象リストへ `lib/core/show*.scm`、10 個の `.sld`、`tests/srfi/test_srfi_159.scm`、`tests/srfi/test_srfi_159_import.scm` を追加）
- [x] [`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md)（Section 2.2 Tangerine Edition の SRFI 159 行を `**◎**` へ更新）

---

## 4. セキュリティ・堅牢性要件 / Security & Robustness Requirements

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-20**（不適切な入力検証） | `show` の出力先不正（非ポート・`#f`/`#t` 以外）、`radix` 範囲外（`2..36` 以外）、負の `precision` / `width`、不正な `comma-rule` や非手続き `string-width` | `show` 入口・数値フォーマット・状態バインディング参照時に型・値域を厳格検査し、不正入力には `error` を送出して fail-closed とする。 |
| **CWE-22 / リソースリーク** | `from-file` 実行中の例外や EOF による入力ポート閉じ忘れ（FD リーク）、パストラバーサル入力 | `from-file` は `dynamic-wind` / `guard` で必ず `close-input-port` を保証し、ファイルオープンエラーを隠蔽せず上位へ伝播させる。 |
| **CWE-400**（リソース枯渇・無限ループ） | 巨大なパディング幅・タブ幅（例: $10^9$ 文字）による OOM、`written` / `pretty` への循環 S 式入力による無限再帰、`columnar` への無限ジェネレータ群入力によるハング | パディング／空白出力幅に上限 `*show-max-pad-width*`（1,048,576 文字）を設定。`written` / `pretty` は共有構造・循環検出（最大深さ／訪問表＋`#n=`/`#n#` あるいは深度・出力打ち切り制御）を備える。`columnar` は全有限カラム終了時または既定安全上限で停止する。 |
| **CWE-674**（無制限再帰・スタック溢れ） | 大規模リストに対する `each-in-list` / `joined*`、長文の `wrapped` / `justified` / `trimmed/lazy`、多行 `tabular` によるコールスタック溢れ | コンビネータ連鎖・行分割・単語折り返し・列マージループをすべて $O(1)$ スタック空間の末尾再帰で実装する。 |
| **Self-Hosting Lint / 追跡性準拠** | `lib/core/show.scm` および `.sld` / テストが `lint_sexpr` 規則（二項 `+`/`*`/`-`、一級 `car`/`cdr` 禁止）や R7RS 追跡性規約に違反する | 新規 `.scm`/`.sld` すべてを `make lint_sexpr` 対象に追加し、`.scm` 先頭に `;; §6.13`、`.sld` 先頭に `;;; Traceability: docs/ref_r7rs_compliance.md` を記載する。 |

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1153-implement-srfi-159-combinator-formatting-and-scheme-show`

### Phase 1: モナディック状態環境コア ＆ 構文マクロ (`lib/core/show.scm`)
1. **状態表現と標準状態変数**:
   - 不変状態オブジェクト `#(proteus-show-state alist)` を定義し、以下の標準状態変数を管理する:
     - 出力制御: `port`, `row`, `col`, `output`, `writer`, `string-width`
     - 書式制御: `width` (既定 `78`), `radix` (既定 `10`), `precision` (既定 `#f`), `pad-char` (既定 `#\space`), `decimal-sep` (既定 `#\.`), `decimal-align` (既定 `#f`), `ellipsis` (既定 `""`), `tab-width` (既定 `8`), `comma-rule` (既定 `#f`), `comma-sep` (既定 `#\,`), `sign-rule` (既定 `#f`), `word-separator?` (既定 `char-whitespace?`), `ambiguous-is-wide?` (既定 `#f`)
   - デフォルト `output` ハンドラが `row`・`col`（改行 `\n`・制御文字・マルチバイト文字幅）を追跡しつつポートへ書き出す。
2. **中核マクロ・手続 (Base コア)**:
   - `show dest fmt ...`: `dest` が `#f` なら文字列返却、`#t` なら `(current-output-port)`、出力ポートならポート書き込み（戻り値は未規定/`(if #f #f)`）。
   - `each fmt ...`, `each-in-list lst`, `call-with-output fmt proc`, `forked fmt1 fmt2 ...`
   - マクロ `fn`, `with`, `with!`（状態内ディスパッチ経由の自己完結 `syntax-rules` 定義）。
   - `nothing`, `nl`, `fl`（`col > 0` 時のみ改行）, `displayed`, `written`, `written-simply`, `pretty`, `pretty-simply`。
   - `written` / `pretty` は共有/循環データ構造および `(pretty width 折り返し)` インデント整形に対応し、`written-simply` / `pretty-simply` は高速・非共有前提の整形を行う。

### Phase 2: Base フォーマッタコンビネータ (Base 残り全識別子)
1. **エスケープ・空白・パディング・トリム・フィット**:
   - `escaped fmt [quote-ch [esc-ch [renamer]]]`, `maybe-escaped fmt pred [quote-ch [esc-ch [renamer]]]`
   - `space-to col`, `tab-to [tab-width]`
   - `padded width fmt ...`, `padded/right width fmt ...`, `padded/both width fmt ...`
   - `trimmed width fmt ...`, `trimmed/right width fmt ...`, `trimmed/both width fmt ...`, `trimmed/lazy width fmt ...`
   - `fitted width fmt ...`, `fitted/right width fmt ...`, `fitted/both width fmt ...`
2. **リスト結合系 (6 手続き)**:
   - `joined proc lst [sep]`, `joined/prefix proc lst [sep]`, `joined/suffix proc lst [sep]`
   - `joined/last proc last-proc lst [sep]`, `joined/dot proc dot-proc obj [sep]`, `joined/range proc start [end [sep]]`
3. **数値書式化 (4 手続き)**:
   - `numeric num [radix [precision [sign-rule [comma-rule [comma-sep [decimal-sep]]]]]]`: 整数・有理数・不正確実数・複素数（`exact` / `<flonum>` / Bignum 対応、基数 `2..36`、丸め桁指定 `precision`）。
   - `numeric/comma`, `numeric/si`（SI 接頭辞 `k, M, G, T, ...` / `m, u, n, ...`）、`numeric/fitted`（桁溢れ時 `#` 埋込等の指定幅フィット）。

### Phase 3: Color・Columnar・Unicode サブライブラリ実装
1. **`color` (10 手続き)**:
   - `as-red`, `as-blue`, `as-green`, `as-yellow`, `as-magenta`, `as-cyan`, `as-white`, `as-black`, `as-bold`, `as-underline`: ANSI SGR コード（`31`..`37`, `30`, `1`, `4`）で出力をラップし、終了後にリセットまたは元の色状態を復元する（ネスト対応）。
2. **`columnar` (12 手続き)**:
   - ジェネレータ変換: `call-with-output-generator fmt proc`, `call-with-output-generators fmts proc`, `string->line-generator str`, `from-file pathname`, `line-numbers [start]`。
   - 列・折り返しレイアウト: `columnar`（通常・`'infinite`・`'left`/`'center`/`'right` 揃え・固定幅／割合幅指定）、`tabular`、`show-columns`、`wrapped`、`wrapped/list`、`wrapped/char`、`justified`。
3. **`unicode` (2 手続き)**:
   - `unicode-terminal-width str`: UTF-8/Unicode コードポイント毎に表示幅を算出（制御文字/結合文字ダイアクリティカル幅 `0`、East Asian Wide/Fullwidth 領域・CJK 漢字・全角かな・全角記号・絵文字範囲幅 `2`、`ambiguous-is-wide?` 状態変数考慮、その他 `1`）。
   - `as-unicode fmt ...`: `string-width` 状態変数を `unicode-terminal-width` に束縛して `padded`/`trimmed`/`columnar` 等の幅計算を Unicode 対応にする。

### Phase 4: AOT 推移的構文再エクスポート ＆ モジュール／ランタイム配線
1. [`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm): ライブラリのエクスポートリストがインポート元ライブラリの `syntax-names`（`fn`, `with`, `with!` 等）を含む場合でも、推移的再エクスポート側（`(srfi 159)`・`(scheme show)`）で `(define fn fn)` のような値エイリアスを生成しないよう、`lookup-exported-syntax-names` 追跡を追加し、[`tests/passes/test_010_library.scm`](../../../../tests/passes/test_010_library.scm) にテストを追加する。
2. 全 10 個の `.sld` ファイル（`lib/srfi/159{,/base,/color,/columnar,/unicode}.sld` および `lib/scheme/show{,/base,/color,/columnar,/unicode}.sld`）を作成する。
3. [`mk/sources.mk`](../../../../mk/sources.mk) ＆ [`mk/build.mk`](../../../../mk/build.mk) へ `lib/core/show*.scm`（4 ファイル）を統合する。
4. [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm) へ `srfi/159`・`scheme/show` 全 10 ライブラリと 64 バインディング（`fn`, `with`, `with!` の `%eval-exported-macro` を含む）を登録する。

### Phase 5: テストスイート整備 ＆ ビルド／品質ゲート統合
1. `tests/srfi/test_srfi_159.scm`: 全 64 識別子・全サブライブラリ機能・境界ケース・CWE 防御・Gauche `(srfi 159)` 出力照合を含む SRFI 64 テストスイートを実装する。
2. `tests/srfi/test_srfi_159_import.scm`: `(srfi 159)`・`(scheme show)`・サブライブラリインポートと `fn`/`with`/`with!`・`columnar`・`as-unicode`・`as-red` を AOT ELF `--target=elf`・`bin/proteus`・`--no-jit`・`--mode=eval`・`bin/proteus-cng`・`bin/proteus-vm` で検証する。
3. [`Makefile`](../../../../Makefile), [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk), [`mk/test_suites.mk`](../../../../mk/test_suites.mk), [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk) を更新し、`make test_srfi_159` および `make lint_sexpr` へ統合する。

### Phase 6: 準拠台帳更新 ＆ 全ゲート検証
1. [`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md) Section 2.2 Tangerine Edition の SRFI 159 行を `**◎**` へ更新する。
2. 必須品質ゲート一式を実行し、全項目 100% PASS を確認したうえで Issue をクローズする。

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] SRFI 159 公式仕様の **全 64 識別子** が 10 個のライブラリ（`(srfi 159)` / `(srfi 159 base|color|columnar|unicode)` および `(scheme show)` / `(scheme show base|color|columnar|unicode)`）からエクスポートされ、AOT stdlib・AOT ELF (`--target=elf`)・`bin/proteus`・`bin/proteus --no-jit`・`bin/proteus --mode=eval`・`bin/proteus-cng`・`bin/proteus-vm` で利用可能であること
- [x] [`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm) で再エクスポート構文（`fn`, `with`, `with!`）が AOT 動作し、`make test_010_library`（または該当パスユニットテスト）が PASS すること
- [x] `tests/srfi/test_srfi_159.scm`（SRFI 64 準拠）および `tests/srfi/test_srfi_159_import.scm` が `make test_srfi_159` として 100% PASS し、Gauche `(srfi 159)` 参考出力および CWE-20/22/400/674 防御が検証されていること
- [x] [`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md) の SRFI 159 ステータスが `**◎**` へ更新されていること
- [x] 以下の必須品質ゲートがすべて PASS すること：
  - `make verify_zero_gauche`
  - `make lint_sexpr` ＆ `make test_lint_sexpr`
  - `make test_r7rs_traceability` ＆ `make test_verify_r7rs_traceability`
  - `make check_scheme_no_diff`
  - `./bootstrap.sh`（3 段階 `stage2 == stage3` ビット完全一致）
  - `make -j4 jit cng vm` ＆ `make test_srfi_159` ＆ `make test_fast`
  - `bash .githooks/pre-commit`

---

## 7. 完了報告 / Resolution Summary

- 完了日: `2026-12-19`
- 実装ブランチ: `feat/1153-implement-srfi-159-combinator-formatting-and-scheme-show`
- 主な成果:
  - **SRFI 159 / `(scheme show)` 全 64 識別子・10 ライブラリ**を実装（`lib/core/show.scm`, `lib/core/show_color.scm`, `lib/core/show_columnar.scm`, `lib/core/show_unicode.scm`, `lib/srfi/159{,/base,/color,/columnar,/unicode}.sld`, `lib/scheme/show{,/base,/color,/columnar,/unicode}.sld`）。
  - SRFI 189 の `nothing` と衝突しないよう内部名を `srfi159-nothing` としエクスポート時に `nothing` へリネーム（`test_srfi_189` 165/165 PASS 維持）。
  - [`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm) に推移的 `%syntax-export` 伝播を追加し、再エクスポートされた構文（`fn`, `with`, `with!`）および `(prefix ...)` / `(rename ...)` インポートの AOT 展開に対応（Pass 010: `34/34` PASS）。
  - [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm) へ全 10 ライブラリ・64 識別子・`%eval-exported-macro` 登録を完了。
  - [`lib/core/show_columnar.scm`](../../../../lib/core/show_columnar.scm) の `from-file` について、`open-input-file` の `#f` 返却時の fail-closed エラー化、および `call-with-output-generator` 内 `call/cc` yield 時に内側 `dynamic-wind` でポートを早期クローズしない制御（`%show-cleanups`＋`guard`＋EOF 時クローズ）を実装。
- 検証結果:
  - `make test_srfi_159`: AOT stdlib **77/77 PASS**、インタプリタ 5 モード（`bin/proteus`, `bin/proteus --no-jit`, `bin/proteus --mode=eval`, `bin/proteus-cng`, `bin/proteus-vm`）全 **PASS**、AOT ELF (`--target=elf`) **PASS**
  - `make test_srfi_189`: **165/165 PASS**
  - `make verify_zero_gauche`: **PASS**
  - `make lint_sexpr`: **469 ファイル PASS** / `make test_lint_sexpr`: **27/27 PASS**
  - `make test_r7rs_traceability`: **137 `.sld` + 62 `lib/core/*.scm` 100% PASS** / `make test_verify_r7rs_traceability`: **9/9 PASS**
  - `make check_scheme_no_diff`: **0 diff lines**（ベースライン `b36703c`）
  - `./bootstrap.sh`: 3 段階 `stage2-modular == stage3-modular` **ビット完全一致**、`bin/proteus-boot` 更新済み
  - `make -j4 jit cng vm`: ビルド成功
  - `make test_fast`: **PASS**（Pass 010: `34/34`, Nanopass Per-Pass: `159/159`, C99 PCH & -O2: `28/28` + `18/18`, Runtime: `27/27`, In-Memory Pipeline: `6/6`）
  - `bash .githooks/pre-commit`: **PASS**
