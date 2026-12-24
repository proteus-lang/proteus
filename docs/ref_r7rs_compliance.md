[Proteus トップ](../README.md) > [ドキュメント一覧](README.md) > **R7RS 仕様準拠状況リファレンス**

---

# Proteus メタコンパイラ R7RS 仕様準拠状況リファレンス (Specification Compliance)

本ドキュメントは、**Proteus (Underlying LISP)** ネイティブ AOT メタコンパイラにおける **R7RS-small (Revised^7 Report on the Algorithmic Language Scheme - Small Language, 2013)** および **R7RS-large (Large Language: Red Edition, Tangerine Edition, Yellow / Orange / Hypnos Dockets, 主要 SRFI)** の仕様準拠状況、対応機能、未対応機能、ならびに該当する仕様番号（Section 番号 / SRFI 番号）を網羅した包括的技術リファレンスである。

- システム全体の設計思想および ABI 規約については、正典仕様書である [DSN-33 (Proteus 包括設計仕様書)](designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md) を参照すること。
- 関連仕様書:
  - [パイプライン・Nanopass 詳細仕様書](spec_pipeline.md)
  - [低レベル IR (LIR) 正典仕様書](spec_lir.md)
  - [ファーストクラス継続 & dynamic-wind 技術仕様書](spec_continuations_and_unwind.md)
- 本ドキュメント末尾の [第 5 章 原典・仕様規格参照情報源](#5-原典仕様規格参照情報源-primary-sources--official-specifications) に、R7RS-small、R7RS-large、および各 SRFI の公式一次情報源リンクをまとめて記載している。

---

## 凡例 (Status Legend)

| 記号 | ステータス | 定義 |
| :---: | :--- | :--- |
| **◎** | **完全サポート (Supported)** | AOT ネイティブコンパイル (x86-64 / AArch64) および Portable C バックエンドで完全動作し、テストスイートで検証済み。 |
| **△** | **部分サポート (Partial)** | 基本機能は動作するが、オプショナル引数の省略や一部機能制限（例: 整数 Fixnum 限定等）がある状態。 |
| **×** | **未サポート (Not Supported)** | 現時点で未実装。将来的な Issue で順次実装が計画されているものを含む。 |
| **✕\*** | **AOT 対象外 (Out of Scope)** | 事前コンパイル型 (AOT) ネイティブコンパイラの特性（スタンドアロン静的バイナリ出力）上、意図的に除外または制限している機能（動的 `eval`, `load`, 対話型 `repl` 等）。 |

---

## 1. R7RS-small 言語仕様準拠状況

### 1.1 式とコア構文 (Section 4: Expressions)

| R7RS 仕様番号 | 構文 / 手続き名 | 形式・記法 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :--- | :---: | :--- | :--- |
| **4.1.1** | 変数参照 (Variable references) | `<variable>` | **◎** | [Pass 040](../src/frontends/scheme/040_analysis.scm) | 静的スコープ解決・レキシカル環境 |
| **4.1.2** | リテラル式 (Literal expressions) | `(quote <datum>)`, `'<datum>` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | 即値・S 式定数化 |
| **4.1.3** | 手続き呼び出し (Procedure calls) | `(<operator> <operand> ...)` | **◎** | [Pass 130](../src/lir/130_lir.scm) | TCO (末尾呼び出し最適化) 完全保証 |
| **4.1.4** | ラムダ式 (Procedures) | `(lambda <formals> <body>)` | **◎** | [Pass 110](../src/frontends/scheme/110_closure_convert.scm) | 固定引数およびレスト引数 `(lambda (x . rest) ...)` 対応 |
| **4.1.5** | 条件式 (Conditionals) | `(if <test> <consequent> <alternate>)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | 2分岐・3分岐条件ジャンプ展開 |
| **4.1.6** | 代入 (Assignments) | `(set! <variable> <expression>)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm)<br>[Pass 130](../src/lir/130_lir.scm) | 局所・大域変数の破壊的再束縛 |
| **4.1.7** | ファイル包含 (Inclusion) | `(include <string1> ...)` | **◎** | [Pass 010](../src/frontends/scheme/010_library.scm) | ソース位置追跡付き静的ファイル結合・再帰インクルード対応 |
| **4.1.7** | ファイル包含 (大文字小文字無視) | `(include-ci <string1> ...)` | **◎** | [Pass 010](../src/frontends/scheme/010_library.scm) | 大小文字フォールディング静的ファイル結合・ソース位置追跡完全対応 ([Issue #659](issues/closed/0500-0999/659-implement-r7rs-include-ci-syntax.md)) |
| **4.2.1** | 条件分岐 (Conditionals) | `(cond <clause1> ...)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | `else` 節およびパイプライン構文 `(=> <proc>)` 完全脱糖 |
| **4.2.1** | メンバマッチング分岐 | `(case <key> <clause1> ...)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm)<br>[Pass 027](../src/frontends/scheme/027_desugar_conditionals.scm) | `else` 節、パイプライン構文 `((datum ...) => <proc>)` および `(else => <proc>)`、`memq` 比較連鎖脱糖 ([Issue #850](issues/closed/0500-0999/850-implement-r7rs-case-syntax-pipeline-arrow-clause.md)) |
| **4.2.1** | 短絡論理積 | `(and <test1> ...)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | ネストした `if` に脱糖 |
| **4.2.1** | 短絡論理和 | `(or <test1> ...)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | 一時束縛付き `if` に脱糖 |
| **4.2.1** | 1方向真分岐 | `(when <test> <body>)` | **◎** | [Pass 020](../src/frontends/scheme/020_macro_expander.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | マクロ展開 |
| **4.2.1** | 1方向偽分岐 | `(unless <test> <body>)` | **◎** | [Pass 020](../src/frontends/scheme/020_macro_expander.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | マクロ展開 |
| **4.2.1** | 条件付き機能展開 | `(cond-expand <ce-clause> ...)` | **◎** | [Pass 010](../src/frontends/scheme/010_library.scm)<br>[eval.scm](../lib/core/eval.scm)<br>[bytecode_compiler.scm](../src/vm/bytecode_compiler.scm) | R7RS 標準機能識別子群 (`r7rs`, `exact-closed`, `ratios`, `exact-complex`, `full-unicode`, `little-endian`, `big-endian`, `proteus` 等) 完全網羅・再帰展開 ([Issue #658](issues/closed/0500-0999/658-expand-r7rs-cond-expand-feature-identifiers.md)) ＆ VM/`eval` 共有展開器対応 ([Issue #1065](issues/closed/1000-1499/1065-implement-r7rs-cond-expand-in-proteus-vm.md)) ＆ 新規 21 SRFI 識別子登録 ([Issue #1217](issues/closed/1000-1499/1217-register-21-new-srfis-in-cond-expand-features.md)) |
| **4.2.1 / 4.3** | 補助構文識別子 (Auxiliary Syntax) | `else`, `=>`, `...`, `_` | **◎** | [Pass 020](../src/frontends/scheme/020_macro_expander.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm)<br>[lib/scheme/base.sld](../lib/scheme/base.sld) | `(scheme base)` エクスポート予約語。`cond`/`case` 分岐補助および `syntax-rules` パターンマッチング照合補助 ([Issue #852](issues/closed/0500-0999/852-complete-missing-r7rs-standard-library-exports-in-base-cxr-and-r5rs.md)) |
| **4.2.2** | 並列束縛 (Binding constructs) | `(let (<binding> ...) <body>)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | 局所変数フレーム・即時適用ラムダ脱糖 |
| **4.2.2** | 名前付き let (Named let) | `(let <variable> (<binding> ...) <body>)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | 局所末尾再帰ループ `letrec` に脱糖 |
| **4.2.2** | 直列束縛 | `(let* (<binding> ...) <body>)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | ネストした `let` に脱糖 |
| **4.2.2** | 相互再帰束縛 | `(letrec (<binding> ...) <body>)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm)<br>[Pass 110](../src/frontends/scheme/110_closure_convert.scm) | 相互再帰クロージャ束縛 |
| **4.2.2** | 評価順序保証相互再帰 | `(letrec* (<binding> ...) <body>)` | **◎** | [Pass 028](../src/frontends/scheme/028_desugar_bindings.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | 左から右への厳密評価・相互再帰脱糖 ([Issue #650](issues/closed/0500-0999/650-implement-r7rs-letrec-star-evaluation-order.md)) |
| **4.2.2** | 多値束縛 | `(let-values (<mv-binding> ...) <body>)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | `call-with-values` に脱糖 ([Issue #538](issues/closed/0500-0999/538-implement-r7rs-multiple-values-call-with-values.md)) |
| **4.2.2** | 直列多値束縛 | `(let*-values (<mv-binding> ...) <body>)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | ネストした `let-values` に脱糖 ([Issue #538](issues/closed/0500-0999/538-implement-r7rs-multiple-values-call-with-values.md)) |
| **4.2.3** | 順序実行 (Sequencing) | `(begin <expression1> ...)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm)<br>[Pass 070](../src/frontends/scheme/070_anf.scm) | 直列実行ブロック・トップレベルスプライシング |
| **4.2.4** | 反復実行 (Iteration) | `(do ((<var> <init> <step>) ...) ...)` | **◎** | [Pass 028](../src/frontends/scheme/028_desugar_bindings.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | 名前付き let (`letrec`) への自動脱糖・並列変数更新・反復コマンド本体実行・複数終了式対応 ([Issue #559](issues/closed/0500-0999/559-implement-r7rs-do-loop-syntax.md)) |
| **4.2.5** | 遅延評価 (Delayed evaluation) | `(delay <expression>)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm)<br>[lib/promise.scm](../lib/core/promise.scm) | SRFI-45 準拠プロミス脱糖 ([Issue #550](issues/closed/0500-0999/550-implement-r7rs-lazy-evaluation-delay-force.md)) |
| **4.2.5** | プロミス強制評価 | `(force <promise>)` | **◎** | [lib/promise.scm](../lib/core/promise.scm) | メモ化・再入可能・トランポリン平坦化評価 ([Issue #550](issues/closed/0500-0999/550-implement-r7rs-lazy-evaluation-delay-force.md)) |
| **4.2.5** | 末尾遅延評価 | `(delay-force <expression>)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm)<br>[lib/promise.scm](../lib/core/promise.scm) | 定数空間反復遅延評価・空間リーク防止 ([Issue #550](issues/closed/0500-0999/550-implement-r7rs-lazy-evaluation-delay-force.md)) |
| **4.2.5** | プロミス生成 | `(make-promise <obj>)` | **◎** | [lib/promise.scm](../lib/core/promise.scm) | 既存プロミス透過・即値プロミス化 ([Issue #550](issues/closed/0500-0999/550-implement-r7rs-lazy-evaluation-delay-force.md)) |
| **4.2.5** | プロミス述語 | `(promise? <obj>)` | **◎** | [lib/promise.scm](../lib/core/promise.scm) | プロミスタグ検査述語 ([Issue #550](issues/closed/0500-0999/550-implement-r7rs-lazy-evaluation-delay-force.md)) |
| **4.2.6** | 動的パラメータ (Dynamic bindings)| `(make-parameter <init> [<conv>])` | **◎** | [lib/parameter.scm](../lib/core/parameter.scm) | 動的環境セル生成 ([Issue #537](issues/closed/0500-0999/537-implement-r7rs-parameters-and-parameterize.md)) |
| **4.2.6** | パラメータ一時束縛 | `(parameterize ((<param> <val>) ...) <body>)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | `dynamic-wind` と連携する復元保証脱糖 |
| **4.2.7** | 例外処理 (Exception handling) | `(guard (<var> <clause1> ...) <body>)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | 動的例外スタック脱糖 ([Issue #531](issues/closed/0500-0999/531-implement-lightweight-exception-handling-guard-raise.md)) |
| **4.2.8** | 準引用 (Quasiquotation) | `(quasiquote <template>)`, `` `<qq-template> `` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | リスト構築 `cons`/`append` へのマクロ脱糖 |
| **4.2.8** | アンクオート (Unquote) | `(unquote <datum>)`, `,<datum>` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | 準引用テンプレート内式の動的評価展開 |
| **4.2.8** | アンクオートスプライス | `(unquote-splicing <datum>)`, `,@<datum>` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | 準引用テンプレート内リストのインライン展開 |
| **4.2.9** | 多重アリティ分岐 (Case-lambda) | `(case-lambda <clause> ...)` | **◎** | [Pass 028](../src/frontends/scheme/028_desugar_bindings.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | 可変個引数パターンマッチング・動的アリティディスパッチ・GC安全スタックマップ ([Issue #609](issues/closed/0500-0999/609-implement-r7rs-case-lambda-syntax.md)) |
| **4.3.1** | 局所マクロ束縛 | `(let-syntax (<binding> ...) <body>)` | **◎** | [Pass 020](../src/frontends/scheme/020_macro_expander.scm) | レキシカルスコープマクロ環境展開・非再帰性保証 ([Issue #657](issues/closed/0500-0999/657-implement-r7rs-let-syntax-and-letrec-syntax.md)) |
| **4.3.1** | 局所再帰マクロ束縛 | `(letrec-syntax (<binding> ...) <body>)` | **◎** | [Pass 020](../src/frontends/scheme/020_macro_expander.scm) | 相互再帰および自己再帰マクロ展開・アリティディスパッチ完全サポート ([Issue #657](issues/closed/0500-0999/657-implement-r7rs-let-syntax-and-letrec-syntax.md)) |
| **4.3.2** | 衛生的マクロ (Pattern language)| `(syntax-rules (<literal> ...) <syntax-rule> ...)` | **◎** | [Pass 020](../src/frontends/scheme/020_macro_expander.scm) | パターン変数・省略記号 `...`・リテラル完全照合 ([Issue #533](issues/closed/0500-0999/533-implement-hygienic-syntax-rules-macro-expander.md)) |
| **4.3.3** | マクロ構文エラー | `(syntax-error <message> <args> ...)` | **◎** | [Pass 020](../src/frontends/scheme/020_macro_expander.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | マクロ展開時および脱糖時エラー検出・明示的コンパイル中断・予約語保護・irritants 報告 ([Issue #647](issues/closed/0500-0999/647-implement-r7rs-syntax-error-syntax.md)) |

---

### 1.2 プログラム構造とモジュール (Section 5: Program Structure)

| R7RS 仕様番号 | 構文 / 項目 | 形式・記法 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :--- | :---: | :--- | :--- |
| **5.1** | プログラム (Programs) | トップレベル式および定義の並び | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | `%program` ノードによる全体構造化 |
| **5.2 / 5.6** | モジュールインポート | `(import <import-set> ...)` | **◎** | [Pass 010](../src/frontends/scheme/010_library.scm) | ライブラリ依存解決・シンボル修飾 (`only`, `except`, `prefix`, `rename` 対応) ([Issue #548](issues/closed/0500-0999/548-implement-r7rs-define-library-and-import-syntax.md)) |
| **5.3.1** | トップレベル変数定義 | `(define <variable> <expression>)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | グローバルシンボル束縛 |
| **5.3.1** | 手続き定義短縮構文 | `(define (<variable> <formals>) <body>)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | `lambda` 束縛への自動脱糖 |
| **5.3.2** | 内部定義 (Internal definitions) | ブロック先頭の `(define ...)` | **◎** | [Pass 028](../src/frontends/scheme/028_desugar_bindings.scm) / [030](../src/frontends/scheme/030_desugar.scm) | 内部変数定義（逐次 `let`）、内部手続き定義・相互再帰（集約 `letrec`）、カリー化短縮構文、スプライシング `begin` 完全対応・固定点ブートストラップ完了 ([Issue #592](issues/closed/0500-0999/592-implement-r7rs-internal-definition-desugaring.md)) |
| **5.3.3** | 多値定義 | `(define-values <formals> <expression>)` | **◎** | [Pass 025](../src/frontends/scheme/025_top_level.scm) / [029](../src/frontends/scheme/029_desugar_dynamic.scm) | トップレベルおよび内部定義対応、ゼロヒープ多値束縛・固定点ブートストラップ完了 ([Issue #560](issues/closed/0500-0999/560-implement-r7rs-define-values-syntax.md)) |
| **5.4** | マクロ定義 (Syntax definitions)| `(define-syntax <keyword> <transformer>)` | **◎** | [Pass 020](../src/frontends/scheme/020_macro_expander.scm) | コンパイル時マクロテーブル登録 |
| **5.5** | レコード型定義 (Record-types) | `(define-record-type <name> (<ctor> ...) <pred> ...)` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | 固定長ベクタ脱糖マクロ・型述語・アクセサ・ミューテータ完備 ([Issue #549](issues/closed/0500-0999/549-implement-r7rs-define-record-type-macro.md)) |
| **5.6** | ライブラリ定義 (Libraries) | `(define-library (<name> ...) <lib-decl> ...)` | **◎** | [Pass 010](../src/frontends/scheme/010_library.scm) | R7RS-small モジュール宣言・フラット展開 ([Issue #548](issues/closed/0500-0999/548-implement-r7rs-define-library-and-import-syntax.md)) |
| **5.6** | シンボルエクスポート | `(export <export-spec> ...)` | **◎** | [Pass 010](../src/frontends/scheme/010_library.scm) | 名前空間公開設定・`rename` 対応 |
| **5.6** | ライブラリ内包宣言 | `(include-library-declarations <string1> ...)` | **◎** | [Pass 010](../src/frontends/scheme/010_library.scm) | ライブラリ宣言節の外部ファイル分割取り込み・再帰展開完全対応 ([Issue #706](issues/closed/0500-0999/706-implement-r7rs-include-library-declarations-and-srfi-193-command-line.md)) |

---

### 1.3 標準手続き・データ型 (Section 6: Standard Procedures)

#### 6.1 等価性述語 (Equivalence Predicates)
| R7RS 仕様番号 | 手続き名 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **6.1** | `eq?` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm) | ポインタ同一性および即値タグの一致判定 |
| **6.1** | `eqv?` | **◎** | [lib/equality.scm](../lib/core/equality.scm) | 数値・文字の同一性を含む R7RS 完全準拠判定 ([Issue #532](issues/closed/0500-0999/532-implement-r7rs-eqv-and-standard-type-predicates.md)) |
| **6.1** | `equal?` | **◎** | [lib/equality.scm](../lib/core/equality.scm) | ペア・ベクタ・文字列・バイトベクタの再帰的同値比較 |

#### 6.2 数値演算 (Numbers: 62-bit Tagged Fixnum Architecture)
| R7RS 仕様番号 | 手続き名 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **6.2.6** | `number?`, `integer?`, `exact?`, `exact-integer?` | **◎** | [lib/predicates.scm](../lib/core/predicates.scm) | 最下位 2-bit タグ (`00b`) による Fixnum 判定 (`(val & 3) == 0`) |
| **6.2.6** | `complex?` | **◎** | [lib/predicates.scm](../lib/core/predicates.scm) | Fixnum・`<ratnum>`・`<flonum>`・`<compnum>` 全数値塔に対する複素数判定完全準拠 ([Issue #714](issues/closed/0500-0999/714-implement-r7rs-scheme-complex-arithmetic-library.md)) |
| **6.2.6** | `real?` | **◎** | [lib/predicates.scm](../lib/core/predicates.scm) | Fixnum・正確有理数 (`<ratnum>`)・浮動小数点数 (`<flonum>`)・虚部ゼロ複素数に対する実数判定完全準拠 ([Issue #712](issues/closed/0500-0999/712-implement-r7rs-inexact-flonums-exactness-conversions-and-ieee-predicates.md)) |
| **6.2.6** | `rational?` | **◎** | [lib/predicates.scm](../lib/core/predicates.scm) | Fixnum・正確有理数 (`<ratnum>`)・有限浮動小数点数に対する有理数判定完全準拠 ([Issue #711](issues/closed/0500-0999/711-implement-r7rs-exact-rationals-rounding-and-rationalize.md)) |
| **6.2.6** | `inexact?` | **◎** | [lib/predicates.scm](../lib/core/predicates.scm)<br>[Pass 129](../src/lir/129_lir_primitives.scm) | `<flonum>` および不正確成分を持つ `<compnum>` に対する不正確性判定完全準拠。LIR AOT コンパイラでのタグ検査 (`fixnum -> #f`, `flonum -> #t`) 直結 ([Issue #712](issues/closed/0500-0999/712-implement-r7rs-inexact-flonums-exactness-conversions-and-ieee-predicates.md), [Issue #851](issues/closed/0500-0999/851-integrate-generic-numeric-tower-dispatch-and-fix-inexact-predicate-in-aot.md)) |
| **6.2.6** | `finite?` | **◎** | [lib/predicates.scm](../lib/core/predicates.scm) | 有限数値判定 (`+inf.0`, `-inf.0`, `+nan.0` を `#f` として識別) ([Issue #712](issues/closed/0500-0999/712-implement-r7rs-inexact-flonums-exactness-conversions-and-ieee-predicates.md)) |
| **6.2.6** | `infinite?`, `nan?` | **◎** | [lib/predicates.scm](../lib/core/predicates.scm) | IEEE 754 無限大 (`+inf.0` / `-inf.0`) および非数 (`+nan.0`) 判定述語 ([Issue #712](issues/closed/0500-0999/712-implement-r7rs-inexact-flonums-exactness-conversions-and-ieee-predicates.md)) |
| **6.2.6** | `zero?`, `positive?`, `negative?` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm) | 符号・ゼロ判定プリミティブ |
| **6.2.6** | `odd?`, `even?` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm) | LSB ビット判定 |
| **6.2.6** | `+`, `-`, `*` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm)<br>[Pass 129](../src/lir/129_lir_primitives.scm)<br>[lib/math.scm](../lib/core/math.scm) | 62-bit 加減乗算、Fixnum 高速パス・汎用数値塔ディスパッチ連携 ([Issue #851](issues/closed/0500-0999/851-integrate-generic-numeric-tower-dispatch-and-fix-inexact-predicate-in-aot.md)) |
| **6.2.6** | `/`, `quotient`, `modulo` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm)<br>[Pass 129](../src/lir/129_lir_primitives.scm)<br>[lib/math.scm](../lib/core/math.scm) | 整数除算・床除算剰余、汎用数値塔除算ディスパッチ ([Issue #610](issues/closed/0500-0999/610-implement-r7rs-base-core-procedures.md), [Issue #851](issues/closed/0500-0999/851-integrate-generic-numeric-tower-dispatch-and-fix-inexact-predicate-in-aot.md)) |
| **6.2.6** | `=`, `<`, `>`, `<=`, `>=` | **◎** | [Pass 129](../src/lir/129_lir_primitives.scm)<br>[Pass 130](../src/lir/130_lir.scm) | 整数比較、分岐融合 (Branch Fusion) 最適化、`=` 汎用数値塔ディスパッチ ([Issue #545](issues/closed/0500-0999/545-implement-condition-branch-flag-fusion.md), [Issue #851](issues/closed/0500-0999/851-integrate-generic-numeric-tower-dispatch-and-fix-inexact-predicate-in-aot.md)) |
| **6.2.6** | `max`, `min` | **◎** | [lib/math.scm](../lib/core/math.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | 1引数以上可変長引数対応、インライン二項連鎖脱糖 (`max-2`/`min-2`)、case-lambda 第一級手続き ([Issue #653](issues/closed/0500-0999/653-implement-r7rs-max-min-variadic-arguments.md)) |
| **6.2.6** | `abs` | **◎** | [compiler/helpers.scm](../src/core/helpers.scm)<br>[lib/math.scm](../lib/core/math.scm) | 絶対値計算プリミティブ |
| **6.2.6** | `floor/`, `floor-quotient`, `floor-remainder` | **◎** | [lib/math.scm](../lib/core/math.scm) | 床除算・剰余ペア (多値および単値) ([Issue #610](issues/closed/0500-0999/610-implement-r7rs-base-core-procedures.md)) |
| **6.2.6** | `truncate/`, `truncate-quotient`, `truncate-remainder` | **◎** | [lib/math.scm](../lib/core/math.scm) | 切り捨て除算・剰余ペア (多値および単値) ([Issue #610](issues/closed/0500-0999/610-implement-r7rs-base-core-procedures.md)) |
| **6.2.6** | `floor`, `ceiling`, `truncate`, `round` | **◎** | [lib/math.scm](../lib/core/math.scm) | 整数・有理数 (`<ratnum>`)・浮動小数点数に対する床・天井・ゼロ方向切り捨て・偶数丸め (round-to-even) 完全準拠 ([Issue #711](issues/closed/0500-0999/711-implement-r7rs-exact-rationals-rounding-and-rationalize.md)) |
| **6.2.6** | `rationalize` | **◎** | [lib/math.scm](../lib/core/math.scm) | 連分数展開 / Stern-Brocot 木探索による許容誤差 `|y|` 内の最簡有理数算出 ([Issue #711](issues/closed/0500-0999/711-implement-r7rs-exact-rationals-rounding-and-rationalize.md)) |
| **6.2.6** | `numerator`, `denominator` | **◎** | [lib/math.scm](../lib/core/math.scm) | GCD 既約正規化・正分母不変条件 (`d > 0`) に基づく分子・分母抽出 ([Issue #711](issues/closed/0500-0999/711-implement-r7rs-exact-rationals-rounding-and-rationalize.md)) |
| **6.2.6** | `remainder`, `gcd`, `lcm`, `square`, `expt` | **◎** | [lib/math.scm](../lib/core/math.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | 切り捨て剰余、ユークリッド互除法 (可変長引数は `gcd-2`/`lcm-2` 左畳み込みへ脱糖)、繰り返し二乗法 O(log n) ([Issue #558](issues/closed/0500-0999/558-implement-r7rs-elementary-integer-math-procedures.md)) |
| **6.2.6** | `exact-integer-sqrt` | **◎** | [lib/math.scm](../lib/core/math.scm) | 平方根整数部と剰余の多値返却 (二分探索法) ([Issue #610](issues/closed/0500-0999/610-implement-r7rs-base-core-procedures.md)) |
| **6.2.6** | `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `exp`, `log`, `sqrt` | **◎** | [lib/math.scm](../lib/core/math.scm)<br>[lib/scheme/inexact.sld](../lib/scheme/inexact.sld) | 純粋 Scheme 範囲縮小・半角変換・Taylor/artanh 級数・完全平方正確判定による超越関数および平方根完全実装 ([Issue #713](issues/closed/0500-0999/713-implement-r7rs-scheme-inexact-transcendental-math-library.md)) |
| **6.2.6** | `make-rectangular`, `make-polar`, `real-part`, `imag-part`, `magnitude`, `angle` | **◎** | [lib/math.scm](../lib/core/math.scm)<br>[lib/scheme/complex.sld](../lib/scheme/complex.sld) | 直交座標・極座標複素数構築（虚部ゼロ時の実数自動降格）、実部・虚部抽出、絶対値 (`magnitude`)・偏角 (`angle`) および複素数四則演算完全準拠 ([Issue #714](issues/closed/0500-0999/714-implement-r7rs-scheme-complex-arithmetic-library.md)) |
| **6.2.6** | `exact`, `inexact` | **◎** | [lib/math.scm](../lib/core/math.scm) | 正確数 (Fixnum / `<ratnum>`) と不正確数 (`<flonum>`) 間の相互変換および R5RS エイリアス (`exact->inexact`, `inexact->exact`) 完全準拠 ([Issue #712](issues/closed/0500-0999/712-implement-r7rs-inexact-flonums-exactness-conversions-and-ieee-predicates.md)) |
| **6.2.6** | `number->string` | **◎** | [lib/string.scm](../lib/core/string.scm) | 基数指定 (2, 8, 10, 16) および Fixnum・有理数 (`p/q`)・浮動小数点数・複素数 (`a+bi`) の完全文字列変換 ([Issue #715](issues/closed/0500-0999/715-implement-r7rs-numeric-tower-reader-printer-and-radix-formatting.md)) |
| **6.2.6** | `string->number` | **◎** | [lib/reader.scm](../lib/core/reader.scm) | 基数 (2, 8, 10, 16)、プレフィックス (`#b`, `#o`, `#d`, `#x`, `#e`, `#i`)、分数 (`p/q`)・小数・指数・`+inf.0`/`-inf.0`/`+nan.0`・複素数 (`a+bi`, `r@θ`) 完全対応 ([Issue #652](issues/closed/0500-0999/652-implement-r7rs-string-to-number-radix-support.md), [Issue #715](issues/closed/0500-0999/715-implement-r7rs-numeric-tower-reader-printer-and-radix-formatting.md)) |

#### 6.3 真偽値 (Booleans)
| R7RS 仕様番号 | 手続き名 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **6.3** | `not` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm) | `#f` 判定 (Scheme の偽値は `#f` のみ) |
| **6.3** | `boolean?` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm) | 即値ブールタグ (`00101111b`, `01101111b`) 判定 |
| **6.3** | `boolean=?` | **◎** | [lib/equality.scm](../lib/core/equality.scm) | 真偽値同値判定 |

#### 6.4 ペアとリスト (Pairs and Lists)
| R7RS 仕様番号 | 手続き名 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **6.4** | `pair?`, `null?` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm) | ヒープペア型タグ判定・空リスト (`'()`) 判定 |
| **6.4** | `cons`, `car`, `cdr` | **◎** | [Pass 060](../src/frontends/scheme/060_lvn.scm)<br>[Pass 130](../src/lir/130_lir.scm) | ペア生成・要素取得、LVN / 純粋アクセサ最適化 |
| **6.4** | `set-car!`, `set-cdr!` | **◎** | [lib/gc.scm](../lib/core/gc.scm) | 破壊的代入、世代別 GC ライトバリア・リメンバーセット記録 |
| **6.4** | `caar`, `cadr`, `cdar`, `cddr` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | `(scheme base)` 標準 2 階層合成アクセサ |
| **6.4 / cxr** | `caaar` 〜 `cddddr` (全 24 種) | **◎** | [lib/scheme/cxr.sld](../lib/scheme/cxr.sld) | `(scheme cxr)` 規定の全 24 種合成ペアアクセサ (`caaar`, `caadr`, `cadar`, `caddr`, `cdaar`, `cdadr`, `cddar`, `cdddr`, `caaaar`, `caaadr`, `caadar`, `caaddr`, `cadaar`, `cadadr`, `caddar`, `cadddr`, `cdaaar`, `cdaadr`, `cdadar`, `cdaddr`, `cddaar`, `cddadr`, `cddar`, `cdddar`, `cddddr`) 完全完備 |
| **6.4** | `list?`, `list`, `length`, `reverse`, `append` | **◎** | [lib/list.scm](../lib/core/list.scm)<br>[lib/predicates.scm](../lib/core/predicates.scm) | 基本リスト操作 (length, reverse, append 完備) |
| **6.4** | `memq`, `memv`, `member` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm) | 要素探索 |
| **6.4** | `assq`, `assv`, `assoc` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm) | 連想リストキー探索 |
| **6.4** | `make-list`, `list-copy` | **◎** | [lib/list.scm](../lib/core/list.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | 浅いスパイン複製・充填生成 ([Issue #551](issues/closed/0500-0999/551-expand-r7rs-standard-library-procedures.md)) |
| **6.4** | `list-tail`, `list-ref`, `list-set!` | **◎** | [lib/list.scm](../lib/core/list.scm) | リスト末尾参照・インデックス取得・破壊的更新 ([Issue #555](issues/closed/0500-0999/555-implement-r7rs-list-accessors-list-tail-ref-set.md)) |

#### 6.5 シンボル (Symbols)
| R7RS 仕様番号 | 手続き名 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **6.5** | `symbol?` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm) | シンボル型タグ判定 |
| **6.5** | `symbol=?` | **◎** | [lib/equality.scm](../lib/core/equality.scm) | シンボル一意比較 |
| **6.5** | `symbol->string`, `string->symbol` | **◎** | [lib/string.scm](../lib/core/string.scm) | グローバルシンボルレジストリ・インターン ([Issue #528](issues/closed/0500-0999/528-implement-static-symbol-interning-and-dead-code-elimination.md)) |

#### 6.6 文字 (Characters)
| R7RS 仕様番号 | 手続き名 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **6.6** | `char?`, `char=?` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm) | 即値文字タグ判定・比較 |
| **6.6** | `char->integer`, `integer->char` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm) | コードポイント相互変換 |
| **6.6** | `char<?`, `char>?`, `char<=?`, `char>=?` | **◎** | [lib/equality.scm](../lib/core/equality.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | 複数引数対応文字順序比較述語 ([Issue #556](issues/closed/0500-0999/556-implement-r7rs-character-comparison-predicates.md)) |
| **6.6** | `char-ci=?`, `char-ci<?`, `char-ci>?`, `char-ci<=?`, `char-ci>=?` | **◎** | [lib/char.scm](../lib/core/char.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | 大文字小文字同一視文字比較 (ASCII Case-folding / Pass 030 連鎖比較脱糖完全準拠) ([Issue #612](issues/closed/0500-0999/612-implement-r7rs-char-ascii-predicates-and-conversions.md)) |
| **6.6** | `char-alphabetic?`, `char-numeric?`, `char-whitespace?` | **◎** | [lib/char.scm](../lib/core/char.scm) | 文字種判定述語 (ASCII 英字・数字・制御改行空白対応) ([Issue #612](issues/closed/0500-0999/612-implement-r7rs-char-ascii-predicates-and-conversions.md)) |
| **6.6** | `char-upper-case?`, `char-lower-case?` | **◎** | [lib/char.scm](../lib/core/char.scm) | 大小文字判定述語 ([Issue #612](issues/closed/0500-0999/612-implement-r7rs-char-ascii-predicates-and-conversions.md)) |
| **6.6** | `digit-value` | **◎** | [lib/char.scm](../lib/core/char.scm) | 数字文字の 10 進数値取得 (0-9、非数字は `#f`) ([Issue #612](issues/closed/0500-0999/612-implement-r7rs-char-ascii-predicates-and-conversions.md)) |
| **6.6** | `char-upcase`, `char-downcase`, `char-foldcase` | **◎** | [lib/char.scm](../lib/core/char.scm) | 大小文字変換・ASCII 単純ケースフォールディング ([Issue #612](issues/closed/0500-0999/612-implement-r7rs-char-ascii-predicates-and-conversions.md)) |

#### 6.7 文字列 (Strings)
| R7RS 仕様番号 | 手続き名 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **6.7** | `string?`, `make-string`, `string-length` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm) | ヒープ文字列アロケーション・長さ取得 |
| **6.7** | `string-ref`, `string-set!` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm) | インデックスアクセスおよびインプレース更新 |
| **6.7** | `string=?` | **◎** | [lib/string.scm](../lib/core/string.scm) | 文字列内容比較 |
| **6.7** | `substring`, `string-append` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm)<br>[lib/string.scm](../lib/core/string.scm) | スライシング・2分木分割結合脱糖 |
| **6.7** | `string-copy`, `string-copy!`, `string-fill!`, `string-map`, `string-for-each` | **◎** | [lib/string.scm](../lib/core/string.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | オーバーラップ安全コピー・充填・反復マッピング ([Issue #551](issues/closed/0500-0999/551-expand-r7rs-standard-library-procedures.md)) |
| **6.7** | `string<?`, `string>?`, `string<=?`, `string>=?` | **◎** | [lib/string.scm](../lib/core/string.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | 複数引数対応辞書式順序比較述語 ([Issue #557](issues/closed/0500-0999/557-implement-r7rs-string-vector-list-conversions-and-string-ordering.md)) |
| **6.7** | `string->list`, `list->string` | **◎** | [lib/string.scm](../lib/core/string.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | 文字列・リスト相互変換 (スライス対応) ([Issue #557](issues/closed/0500-0999/557-implement-r7rs-string-vector-list-conversions-and-string-ordering.md)) |
| **6.7** | `string` | **◎** | [lib/string.scm](../lib/core/string.scm)<br>[Pass 026](../src/frontends/scheme/026_desugar_constructors.scm) | 可変長引数文字並びからの文字列構築 (Pass 026 脱糖およびランタイム第一級関数) ([Issue #610](issues/closed/0500-0999/610-implement-r7rs-base-core-procedures.md)) |
| **6.7** | `string-ci=?`, `string-ci<?`, `string-ci>?`, `string-ci<=?`, `string-ci>=?` | **◎** | [lib/string.scm](../lib/core/string.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | 大文字小文字同一視辞書式順序比較 (Pass 030 連鎖比較脱糖対応) ([Issue #612](issues/closed/0500-0999/612-implement-r7rs-char-ascii-predicates-and-conversions.md)) |
| **6.7** | `string-upcase`, `string-downcase`, `string-foldcase` | **◎** | [lib/string.scm](../lib/core/string.scm) | 文字列大小文字変換およびケースフォールディング (`string-map` 連携) ([Issue #612](issues/closed/0500-0999/612-implement-r7rs-char-ascii-predicates-and-conversions.md)) |

#### 6.8 ベクタ (Vectors)
| R7RS 仕様番号 | 手続き名 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **6.8** | `vector?`, `make-vector`, `vector` | **◎** | [lib/vector.scm](../lib/core/vector.scm) | 連続ヒープベクタ型 ([Issue #536](issues/closed/0500-0999/536-implement-complete-r7rs-vectors-and-indexing.md)) |
| **6.8** | `vector-length`, `vector-ref`, `vector-set!` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm) | O(1) ランダムアクセス・更新 |
| **6.8** | `vector-copy`, `vector-copy!`, `vector-append`, `vector-fill!` | **◎** | [lib/vector.scm](../lib/core/vector.scm)<br>[Pass 026](../src/frontends/scheme/026_desugar_constructors.scm) | スライス複製・破壊的転送・充填。第一級手続きおよび 3〜5 引数 `vector-copy!` 完全対応 ([Issue #848](issues/closed/0500-0999/848-reify-macro-only-io-and-vector-operations-to-first-class-procedures.md)) |
| **6.8** | `vector->list`, `list->vector` | **◎** | [lib/vector.scm](../lib/core/vector.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | リスト・ベクタ相互変換 |
| **6.8** | `vector-map`, `vector-for-each` | **◎** | [lib/vector.scm](../lib/core/vector.scm) | ベクタ要素マッピング・走査 |
| **6.8** | `vector->string`, `string->vector` | **◎** | [lib/vector.scm](../lib/core/vector.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | 文字列・ベクタ直接相互変換 (スライス対応) ([Issue #557](issues/closed/0500-0999/557-implement-r7rs-string-vector-list-conversions-and-string-ordering.md)) |

#### 6.9 バイトベクタ (Bytevectors)
| R7RS 仕様番号 | 手続き名 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **6.9** | `bytevector?`, `make-bytevector`, `bytevector` | **◎** | [lib/bytevector.scm](../lib/core/bytevector.scm) | 8-bit 生バイト配列型 ([Issue #535](issues/closed/0500-0999/535-implement-r7rs-bytevectors-for-binary-security.md)) |
| **6.9** | `bytevector-length`, `bytevector-u8-ref`, `bytevector-u8-set!` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm) | バイト単位の読み書き |
| **6.9** | `bytevector-copy`, `bytevector-copy!`, `bytevector-append`, `bytevector=?`| **◎** | [lib/bytevector.scm](../lib/core/bytevector.scm)<br>[Pass 026](../src/frontends/scheme/026_desugar_constructors.scm) | メモリブロック高速コピー・比較。第一級手続きおよび 3〜5 引数 `bytevector-copy!` 完全対応 ([Issue #848](issues/closed/0500-0999/848-reify-macro-only-io-and-vector-operations-to-first-class-procedures.md)) |
| **6.9** | `utf8->string`, `string->utf8` | **◎** | [lib/bytevector.scm](../lib/core/bytevector.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | UTF-8 エンコード / デコード変換 |

#### 6.10 制御機能・継続・多値 (Control Features)
| R7RS 仕様番号 | 手続き名 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **6.10** | `procedure?` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm) | 手続き型タグ判定 |
| **6.10** | `apply` | **◎** | [Pass 110](../src/frontends/scheme/110_closure_convert.scm)<br>[Pass 130](../src/lir/130_lir.scm) | クロージャへの可変長引数アンパック呼び出し |
| **6.10** | `call-with-current-continuation`, `call/cc` | **◎** | [spec_continuations_and_unwind.md](spec_continuations_and_unwind.md) | スタックセグメントコピー方式ファーストクラス継続 ([Issue #540](issues/closed/0500-0999/540-implement-full-first-class-call-with-current-continuation-call-cc.md)) |
| **6.10** | `dynamic-wind` | **◎** | [lib/continuation.scm](../lib/core/continuation.scm) | LCA (Lowest Common Ancestor) による unwind/rewind 遷移 |
| **6.10** | `values`, `call-with-values` | **◎** | [lib/values.scm](../lib/core/values.scm) | ゼロアロケーション多値返却・受け渡し ABI ([Issue #538](issues/closed/0500-0999/538-implement-r7rs-multiple-values-call-with-values.md)) |
| **6.10** | `map`, `for-each` (複数引数リスト版) | **◎** | [lib/list.scm](../lib/core/list.scm) | 単一リスト・2リスト高速走査および任意複数リスト引数対応 (最短終了) ([Issue #610](issues/closed/0500-0999/610-implement-r7rs-base-core-procedures.md)) |

#### 6.11 例外機構 (Exceptions)
| R7RS 仕様番号 | 手続き名 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **6.11** | `with-exception-handler` | **◎** | [lib/exception.scm](../lib/core/exception.scm) | 動的例外ハンドラ登録 ([Issue #531](issues/closed/0500-0999/531-implement-lightweight-exception-handling-guard-raise.md)) |
| **6.11** | `raise`, `raise-continuable` | **◎** | [lib/exception.scm](../lib/core/exception.scm) | 脱出型・復帰型例外送出 |
| **6.11** | `error` | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | エラーオブジェクト生成・送出マクロ |
| **6.11** | `error-object?`, `error-object-message`, `error-object-irritants` | **◎** | [lib/exception.scm](../lib/core/exception.scm) | エラー情報抽出アクセサ |
| **6.11** | `read-error?`, `file-error?` | **◎** | [lib/exception.scm](../lib/core/exception.scm) | エラーカテゴリ型判定 |

#### 6.12 環境と動的評価 (Environments and Evaluation)
| R7RS 仕様番号 | 手続き名 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **6.12** | `environment` | **◎** | [lib/eval.scm](../lib/core/eval.scm) | R7RS 第一級環境指定子。`(scheme base)` 等のインポート指定子および `only`, `except`, `prefix`, `rename` 修飾子に対応 ([Issue #716](issues/closed/0500-0999/716-implement-r7rs-environment-specifiers-and-library-import-environments.md)) |
| **6.12** | `eval` | **◎** | [lib/eval.scm](../lib/core/eval.scm) | R7RS 準拠オンデマンド埋め込み型メタ循環評価器。環境指定子・動的クロージャ・多値・例外・末尾再帰に完全対応 ([Issue #717](issues/closed/0500-0999/717-implement-r7rs-scheme-eval-embedded-metacircular-evaluator.md)) |
| **6.12** | `scheme-report-environment`, `null-environment`, `interaction-environment` | **◎** | [lib/eval.scm](../lib/core/eval.scm) | R5RS/R7RS 互換の環境指定子および対話型可変グローバル環境 ([Issue #716](issues/closed/0500-0999/716-implement-r7rs-environment-specifiers-and-library-import-environments.md)) |

#### 6.13 入出力とポート (Input and Output)

##### 6.13.1 ポート (Ports)
| R7RS 仕様番号 | 手続き名 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **6.13.1** | `call-with-port` | **◎** | [lib/port.scm](../lib/core/port.scm) | ポートスコープ保護・自動クローズ実行 |
| **6.13.1** | `port?`, `input-port?`, `output-port?` | **◎** | [lib/port.scm](../lib/core/port.scm) | ポート型述語 ([Issue #537](issues/closed/0500-0999/537-implement-r7rs-parameters-and-parameterize.md)) |
| **6.13.1** | `textual-port?`, `binary-port?` | **◎** | [lib/port.scm](../lib/core/port.scm) | テキスト/バイナリ識別述語 |
| **6.13.1** | `port-open?` | **◎** | [lib/port.scm](../lib/core/port.scm) | ポート開放状態判定述語 |
| **6.13.1** | `input-port-open?`, `output-port-open?` | **◎** | [lib/port.scm](../lib/core/port.scm) | 入力ポート / 出力ポートの個別開放状態判定述語 ([Issue #705](issues/closed/0500-0999/705-implement-r7rs-base-remaining-procedures-and-features.md)) |
| **6.13.1** | `close-port`, `close-input-port`, `close-output-port` | **◎** | [lib/port.scm](../lib/core/port.scm) | ポートクローズ |
| **6.13.1** | `current-input-port`, `current-output-port`, `current-error-port` | **◎** | [lib/port.scm](../lib/core/port.scm) | 標準入力 (`fd 0`)・標準出力 (`fd 1`)・標準エラー出力 (`fd 2`) |
| **6.13.1** | `open-input-file`, `open-binary-input-file` | **◎** | [lib/port.scm](../lib/core/port.scm) | POSIX `open` システムコールラッパー (読み取り) ([Issue #651](issues/closed/0500-0999/651-implement-r7rs-scheme-file-high-level-ports-and-file-ops.md)) |
| **6.13.1** | `open-output-file`, `open-binary-output-file` | **◎** | [lib/port.scm](../lib/core/port.scm) | POSIX `open` システムコールラッパー (4096B バッファ付き書き込み) ([Issue #651](issues/closed/0500-0999/651-implement-r7rs-scheme-file-high-level-ports-and-file-ops.md)) |
| **6.13.1** | `call-with-input-file`, `call-with-output-file` | **◎** | [lib/port.scm](../lib/core/port.scm) | ファイルオープン・手続き実行・例外安全自動クローズ ([Issue #651](issues/closed/0500-0999/651-implement-r7rs-scheme-file-high-level-ports-and-file-ops.md)) |
| **6.13.1** | `with-input-from-file`, `with-output-to-file` | **◎** | [lib/port.scm](../lib/core/port.scm) | カレントポート動的パラメータ一時付け替え実行 ([Issue #651](issues/closed/0500-0999/651-implement-r7rs-scheme-file-high-level-ports-and-file-ops.md)) |
| **6.13.1** | `open-input-string`, `open-output-string`, `get-output-string` | **◎** | [lib/port.scm](../lib/core/port.scm) | メモリ上文字列ポート ([Issue #534](issues/closed/0500-0999/534-implement-r7rs-string-ports.md)) |
| **6.13.1** | `open-input-bytevector`, `open-output-bytevector`, `get-output-bytevector` | **◎** | [lib/port.scm](../lib/core/port.scm) | メモリ上バイナリバイトベクタポート完全実装 ([Issue #660](issues/closed/0500-0999/660-implement-r7rs-bytevector-ports-and-ready-predicates.md)) |

##### 6.13.2 入力手続き (Input Procedures)
| R7RS 仕様番号 | 手続き名 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **6.13.2** | `read` | **◎** | [lib/reader.scm](../lib/core/reader.scm) | 自前完全再帰下降 S 式パーサ |
| **6.13.2** | `read-char`, `peek-char` | **◎** | [lib/port.scm](../lib/core/port.scm)<br>[lib/posix.scm](../lib/core/posix.scm) | 1文字先読み・消費（第一級手続き・インラインマクロ両立） ([Issue #848](issues/closed/0500-0999/848-reify-macro-only-io-and-vector-operations-to-first-class-procedures.md)) |
| **6.13.2** | `read-line` | **◎** | [lib/port.scm](../lib/core/port.scm) | 行末改行までの 1 行文字列読み取り（第一級手続き・インラインマクロ両立） ([Issue #848](issues/closed/0500-0999/848-reify-macro-only-io-and-vector-operations-to-first-class-procedures.md)) |
| **6.13.2** | `char-ready?` | **◎** | [lib/port.scm](../lib/core/port.scm)<br>[lib/posix.scm](../lib/core/posix.scm) | R7RS §6.13.2 準拠文字入力準備状態判定。POSIX `poll` / `ppoll` システムコール連携による真の非ブロッキング準備状態検出（第一級手続き・インラインマクロ両立） ([Issue #660](issues/closed/0500-0999/660-implement-r7rs-bytevector-ports-and-ready-predicates.md), [Issue #849](issues/closed/0500-0999/849-implement-true-non-blocking-readiness-for-char-and-u8-ready.md)) |
| **6.13.2** | `read-string` | **◎** | [lib/port.scm](../lib/core/port.scm) | R7RS §6.13.2 準拠 k 文字一括読み取り（第一級手続き・インラインマクロ両立） ([Issue #847](issues/closed/0500-0999/847-implement-missing-r7rs-io-read-string-and-bytevector.md), [Issue #848](issues/closed/0500-0999/848-reify-macro-only-io-and-vector-operations-to-first-class-procedures.md)) |
| **6.13.2** | `read-u8`, `peek-u8` | **◎** | [lib/port.scm](../lib/core/port.scm) | 1 バイト先読み・消費（第一級手続き・インラインマクロ両立） ([Issue #848](issues/closed/0500-0999/848-reify-macro-only-io-and-vector-operations-to-first-class-procedures.md)) |
| **6.13.2** | `u8-ready?` | **◎** | [lib/port.scm](../lib/core/port.scm)<br>[lib/posix.scm](../lib/core/posix.scm) | R7RS §6.13.2 準拠バイト入力準備状態判定。POSIX `poll` / `ppoll` システムコール連携による真の非ブロッキング準備状態検出（第一級手続き・インラインマクロ両立） ([Issue #660](issues/closed/0500-0999/660-implement-r7rs-bytevector-ports-and-ready-predicates.md), [Issue #849](issues/closed/0500-0999/849-implement-true-non-blocking-readiness-for-char-and-u8-ready.md)) |
| **6.13.2** | `read-bytevector`, `read-bytevector!` | **◎** | [lib/port.scm](../lib/core/port.scm)<br>[lib/bytevector.scm](../lib/core/bytevector.scm) | R7RS §6.13.2 準拠バイナリデータの一括・バッファ直接読み出し（第一級手続き・インラインマクロ両立） ([Issue #847](issues/closed/0500-0999/847-implement-missing-r7rs-io-read-string-and-bytevector.md), [Issue #848](issues/closed/0500-0999/848-reify-macro-only-io-and-vector-operations-to-first-class-procedures.md)) |
| **6.13.2** | `eof-object?`, `eof-object` | **◎** | [compiler/primitives.scm](../src/core/primitives.scm) | EOF 即値タグ判定 (`0x4F`) |

##### 6.13.3 出力手続き (Output Procedures)
| R7RS 仕様番号 | 手続き名 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **6.13.3** | `write`, `display` | **◎** | [lib/printer.scm](../lib/core/printer.scm) | S 式シリアライザおよび文字列表現出力（循環データ安全・datum label 対応、第一級手続き） |
| **6.13.3** | `write-char`, `write-string`, `newline` | **◎** | [lib/port.scm](../lib/core/port.scm)<br>[lib/posix.scm](../lib/core/posix.scm)<br>[lib/printer.scm](../lib/core/printer.scm) | バッファ付きテキスト出力および改行手続き（第一級手続き・インラインマクロ両立） ([Issue #848](issues/closed/0500-0999/848-reify-macro-only-io-and-vector-operations-to-first-class-procedures.md)) |
| **6.13.3** | `write-u8` | **◎** | [lib/port.scm](../lib/core/port.scm) | 1 バイト生データ出力（第一級手続き・インラインマクロ両立） ([Issue #848](issues/closed/0500-0999/848-reify-macro-only-io-and-vector-operations-to-first-class-procedures.md)) |
| **6.13.3** | `write-bytevector` | **◎** | [lib/port.scm](../lib/core/port.scm)<br>[lib/bytevector.scm](../lib/core/bytevector.scm) | バイトベクタ一括出力（第一級手続き・インラインマクロ両立） ([Issue #848](issues/closed/0500-0999/848-reify-macro-only-io-and-vector-operations-to-first-class-procedures.md)) |
| **6.13.3** | `flush-output-port` | **◎** | [lib/port.scm](../lib/core/port.scm) | 出力バッファ強制フラッシュ（第一級手続き・インラインマクロ両立） ([Issue #848](issues/closed/0500-0999/848-reify-macro-only-io-and-vector-operations-to-first-class-procedures.md)) |
| **6.13.3** | `write-shared`, `write-simple` | **◎** | [lib/printer.scm](../lib/core/printer.scm) | 共有・循環参照表記（`#1=` / `#1#`）出力、木構造高速出力、第一級手続き ([Issue #656](issues/closed/0500-0999/656-implement-r7rs-write-simple-and-write-shared.md)) |

#### 6.14 システムインターフェース (System Interface)
| R7RS 仕様番号 | 手続き名 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **6.14** | `exit`, `emergency-exit` | **◎** | [lib/posix.scm](../lib/core/posix.scm) | POSIX `sys-exit` 終了コード返却 |
| **6.14** | `load` | **◎** | [lib/eval.scm](../lib/core/eval.scm) | ソースファイル動的読み込み・評価手続き `(load <filename> [<environment-specifier>])` 完全実装 ([Issue #718](issues/closed/0500-0999/718-implement-r7rs-scheme-load-repl-and-r5rs-full-compliance.md)) |
| **6.14** | `file-exists?`, `delete-file` | **◎** | [lib/posix.scm](../lib/core/posix.scm) | POSIX `sys-access`(21) および `sys-unlink`(87) システムコール連携 ([Issue #651](issues/closed/0500-0999/651-implement-r7rs-scheme-file-high-level-ports-and-file-ops.md)) |
| **6.14** | `command-line` | **◎** | [lib/posix.scm](../lib/core/posix.scm)<br>[lib/srfi/193.sld](../lib/srfi/193.sld) | POSIX `argc`/`argv` 直接取得および SRFI 193 パラメータ更新完全対応 ([Issue #706](issues/closed/0500-0999/706-implement-r7rs-include-library-declarations-and-srfi-193-command-line.md)) |
| **6.14** | `get-environment-variable`, `get-environment-variables` | **◎** | [lib/posix.scm](../lib/core/posix.scm) | POSIX `environ` 走査・連想リスト構築 ([Issue #611](issues/closed/0500-0999/611-implement-r7rs-process-context-environment-variables.md)) |
| **6.14** | `current-second`, `current-jiffy`, `jiffies-per-second` | **◎** | [lib/scheme/time.sld](../lib/scheme/time.sld)<br>[lib/posix.scm](../lib/core/posix.scm) | POSIX clock_gettime (REALTIME / MONOTONIC) 直結ナノ秒精度時間取得・1M jiffies/sec ([Issue #661](issues/closed/0500-0999/661-implement-r7rs-scheme-time-procedures.md)) |
| **6.14** | `features` | **◎** | [lib/posix.scm](../lib/core/posix.scm) | `cond-expand` で有効な機能識別子シンボルリスト返却手続き ([Issue #705](issues/closed/0500-0999/705-implement-r7rs-base-remaining-procedures-and-features.md))。新規 21 SRFI 識別子（全 32 SRFI 識別子）を登録 ([Issue #1217](issues/closed/1000-1499/1217-register-21-new-srfis-in-cond-expand-features.md)) |

---

### 1.4 R7RS-small 標準 16 ライブラリ別網羅表

| ライブラリ識別子 | 主な責務・内容 | サポート率 | 内部実装ファイル | 主なサポート機能 / 未サポート理由 |
| :--- | :--- | :--- | :--- | :--- |
| `(scheme base)` | コア構文、算術、リスト、ベクタ、継続、多値、ポート | **◎ 100%** | [lib/scheme/base.sld](../lib/scheme/base.sld)<br>([lib/*.scm](../lib/)) | 構文・`call/cc`・多値・ベクタ・GC・数値塔（整数・有理数・浮動小数点数・複素数）・多引数 map/for-each・`input/output-port-open?`・`features` 完備。補助構文 (`...`, `=>`, `_`, `else`) および全エクスポート補完 ([Issue #562](issues/closed/0500-0999/562-implement-r7rs-standard-library-definitions-sld.md), [Issue #610](issues/closed/0500-0999/610-implement-r7rs-base-core-procedures.md), [Issue #705](issues/closed/0500-0999/705-implement-r7rs-base-remaining-procedures-and-features.md), [Issue #711](issues/closed/0500-0999/711-implement-r7rs-exact-rationals-rounding-and-rationalize.md)–[Issue #715](issues/closed/0500-0999/715-implement-r7rs-numeric-tower-reader-printer-and-radix-formatting.md), [Issue #852](issues/closed/0500-0999/852-complete-missing-r7rs-standard-library-exports-in-base-cxr-and-r5rs.md)) |
| `(scheme case-lambda)` | 可変個引数パターンマッチング | **◎ 100%** | [lib/scheme/case-lambda.sld](../lib/scheme/case-lambda.sld)<br>[Pass 028](../src/frontends/scheme/028_desugar_bindings.scm) | `case-lambda` 構文の完全脱糖サポート（固定引数・可変個レスト引数・動的引数数ディスパッチ・引数不一致時例外 `raise`） ([Issue #609](issues/closed/0500-0999/609-implement-r7rs-case-lambda-syntax.md)) |
| `(scheme char)` | 大文字小文字変換・分類・同一視比較 | **◎ 100% (ASCII)** | [lib/scheme/char.sld](../lib/scheme/char.sld)<br>([lib/char.scm](../lib/core/char.scm)<br>[lib/string.scm](../lib/core/string.scm)) | 全 22 識別子完備（文字種判定 6 種、大小文字変換・フォールディング 3 種、`char-ci*` 5 種、文字列大小変換 3 種、`string-ci*` 5 種、Pass 030 連鎖比較脱糖対応） ([Issue #612](issues/closed/0500-0999/612-implement-r7rs-char-ascii-predicates-and-conversions.md)) |
| `(scheme complex)` | 複素数算術 | **◎ 100%** | [lib/scheme/complex.sld](../lib/scheme/complex.sld)<br>([lib/math.scm](../lib/core/math.scm)) | 全 6 識別子完備 (`make-rectangular`, `make-polar`, `real-part`, `imag-part`, `magnitude`, `angle`) および複素数四則演算統合 ([Issue #714](issues/closed/0500-0999/714-implement-r7rs-scheme-complex-arithmetic-library.md)) |
| `(scheme cxr)` | `caaa...r` 〜 `cddddr` (全 28 種) | **◎ 100%** | [lib/scheme/cxr.sld](../lib/scheme/cxr.sld) | R7RS 規定の全 28 種合成ペアアクセサをライブラリ定義内で完備 ([Issue #852](issues/closed/0500-0999/852-complete-missing-r7rs-standard-library-exports-in-base-cxr-and-r5rs.md)) |
| `(scheme eval)` | 動的評価 (`eval`, `environment`) | **◎ 100%** | [lib/scheme/eval.sld](../lib/scheme/eval.sld)<br>([lib/eval.scm](../lib/core/eval.scm)) | 全 2 識別子完備 (`eval`, `environment`) ([Issue #716](issues/closed/0500-0999/716-implement-r7rs-environment-specifiers-and-library-import-environments.md), [Issue #717](issues/closed/0500-0999/717-implement-r7rs-scheme-eval-embedded-metacircular-evaluator.md)) |
| `(scheme file)` | ファイル入出力 | **◎ 100%** | [lib/scheme/file.sld](../lib/scheme/file.sld)<br>([lib/posix.scm](../lib/core/posix.scm)<br>[lib/port.scm](../lib/core/port.scm)) | 上位ファイルポート・動的カレントポート切り替え・例外安全自動クローズ・システムファイル操作完備 ([Issue #651](issues/closed/0500-0999/651-implement-r7rs-scheme-file-high-level-ports-and-file-ops.md)) |
| `(scheme inexact)` | 浮動小数点数・超越関数 | **◎ 100%** | [lib/scheme/inexact.sld](../lib/scheme/inexact.sld)<br>([lib/math.scm](../lib/core/math.scm)<br>[lib/predicates.scm](../lib/core/predicates.scm)) | 全 12 識別子完備 (`acos`, `asin`, `atan`, `cos`, `sin`, `tan`, `exp`, `log`, `sqrt`, `finite?`, `infinite?`, `nan?`) ([Issue #712](issues/closed/0500-0999/712-implement-r7rs-inexact-flonums-exactness-conversions-and-ieee-predicates.md), [Issue #713](issues/closed/0500-0999/713-implement-r7rs-scheme-inexact-transcendental-math-library.md)) |
| `(scheme lazy)` | 遅延評価 (`delay`, `force`) | **◎ 100%** | [lib/scheme/lazy.sld](../lib/scheme/lazy.sld)<br>([lib/promise.scm](../lib/core/promise.scm)) | SRFI-45 準拠プロミス完備 (`delay`, `force`, `delay-force`, `make-promise`) ([Issue #550](issues/closed/0500-0999/550-implement-r7rs-lazy-evaluation-delay-force.md)) |
| `(scheme load)` | スクリプト動的ロード | **◎ 100%** | [lib/scheme/load.sld](../lib/scheme/load.sld)<br>([lib/eval.scm](../lib/core/eval.scm)) | 全 1 識別子完備 (`load`) ([Issue #718](issues/closed/0500-0999/718-implement-r7rs-scheme-load-repl-and-r5rs-full-compliance.md)) |
| `(scheme process-context)` | プロセス環境 (`exit`, `command-line`, `get-environment-variable`) | **◎ 100%** | [lib/scheme/process-context.sld](../lib/scheme/process-context.sld)<br>([lib/posix.scm](../lib/core/posix.scm)) | `exit`, `emergency-exit`, `command-line`, `get-environment-variable`, `get-environment-variables` 完備 ([Issue #611](issues/closed/0500-0999/611-implement-r7rs-process-context-environment-variables.md)) |
| `(scheme r5rs)` | R5RS 互換仕様シンボル群 | **◎ 100%** | [lib/scheme/r5rs.sld](../lib/scheme/r5rs.sld)<br>([lib/eval.scm](../lib/core/eval.scm)) | R5RS 標準全シンボル（動的評価・ロード・環境指定子・数値塔相互変換・丸め・三角関数含む）の互換エクスポート完備 ([Issue #718](issues/closed/0500-0999/718-implement-r7rs-scheme-load-repl-and-r5rs-full-compliance.md), [Issue #852](issues/closed/0500-0999/852-complete-missing-r7rs-standard-library-exports-in-base-cxr-and-r5rs.md)) |
| `(scheme read)` | S 式リーダー (`read`) | **◎ 100%** | [lib/scheme/read.sld](../lib/scheme/read.sld)<br>([lib/reader.scm](../lib/core/reader.scm)) | 自前完全再帰下降パーサ完備 |
| `(scheme repl)` | 対話型 REPL | **◎ 100%** | [lib/scheme/repl.sld](../lib/scheme/repl.sld)<br>([lib/eval.scm](../lib/core/eval.scm)) | 全 1 識別子完備 (`interaction-environment`) ([Issue #716](issues/closed/0500-0999/716-implement-r7rs-environment-specifiers-and-library-import-environments.md), [Issue #718](issues/closed/0500-0999/718-implement-r7rs-scheme-load-repl-and-r5rs-full-compliance.md)) |
| `(scheme time)` | 時間計測 (`current-second`, `current-jiffy`, `jiffies-per-second`) | **◎ 100%** | [lib/scheme/time.sld](../lib/scheme/time.sld)<br>[lib/posix.scm](../lib/core/posix.scm) | POSIX clock_gettime システムコール直結、R7RS-small (scheme time) 全 3 手続き完全実装 ([Issue #661](issues/closed/0500-0999/661-implement-r7rs-scheme-time-procedures.md)) |
| `(scheme write)` | S 式ライター (`write`, `display`, `write-shared`, `write-simple`) | **◎ 100%** | [lib/scheme/write.sld](../lib/scheme/write.sld)<br>([lib/printer.scm](../lib/core/printer.scm)) | `write`, `display`, `write-shared`, `write-simple` 完備。SRFI 38 / R7RS datum label 循環・共有表記対応 ([Issue #656](issues/closed/0500-0999/656-implement-r7rs-write-simple-and-write-shared.md)) |

---

## 2. R7RS-large 言語仕様準拠状況

Scheme Working Group 2 (WG2) が主導する **R7RS-large** は、Scheme コミュニティで広く利用されている SRFI 群を機能グループ別に段階的に標準化（エディションおよびドケット策定）する仕様体系である。

### 2.1 Red Edition (データ構造・アルゴリズム: Data Structures & Algorithms)

2016 年に凍結投票を経て正式策定された最初の R7RS-large 仕様であり、データ構造・アルゴリズム関連の **全 17 ライブラリ** から構成される（R7RS-small 全ライブラリを含む）。

| 仕様番号 / SRFI | ライブラリ識別子 | 名称・対象機能 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :--- | :---: | :--- | :--- |
| **SRFI 1** | `(scheme list)` | Lists (高機能リスト処理: `fold`, `unfold`, `filter`, `take`, `drop` 等) | **◎** | [lib/list.scm](../lib/core/list.scm)<br>[lib/srfi/1.sld](../lib/srfi/1.sld)<br>[lib/scheme/list.sld](../lib/scheme/list.sld) | Constructors, Predicates, Selectors, Fold/Unfold, Searching/Filtering, Alist 操作を完全実装・TCO 最適化済 ([Issue #648](issues/closed/0500-0999/648-implement-srfi-1-higher-order-list-procedures.md)) |
| **SRFI 14** | `(scheme charset)` | Character Sets (文字集合 Char-Set) | **◎** | [lib/charset.scm](../lib/core/charset.scm)<br>[lib/srfi/14.sld](../lib/srfi/14.sld)<br>[lib/scheme/charset.sld](../lib/scheme/charset.sld) | R7RS-large Red Edition / SRFI 14 文字集合完全準拠。256-bit ビットマップ表現、O(1) 集合代数演算、カーソル・反復、全 17 標準文字集合定数完備 ([Issue #708](issues/closed/0500-0999/708-implement-srfi-14-character-sets.md)) |
| **SRFI 41** | `(scheme stream)` | Streams (遅延評価ストリーム) | **◎** | [lib/stream.scm](../lib/core/stream.scm)<br>[lib/srfi/41.sld](../lib/srfi/41.sld)<br>[lib/scheme/stream.sld](../lib/scheme/stream.sld) | R7RS-large Red Edition / SRFI 41 遅延ストリーム完全準拠。`stream-cons`, `stream-lambda`, `define-stream`, `stream-let`, `stream-of` 内包表記、無限ストリーム走査完備 ([Issue #703](issues/closed/0500-0999/703-implement-srfi-41-streams.md)) |
| **SRFI 101** | `(scheme rlist)` | Purely Functional Random-Access Lists (純粋関数型ランダムアクセスリスト) | **◎** | [lib/rlist.scm](../lib/core/rlist.scm)<br>[lib/srfi/101.sld](../lib/srfi/101.sld)<br>[lib/scheme/rlist.sld](../lib/scheme/rlist.sld) | R7RS-large Red Edition / SRFI 101 純粋関数型ランダムアクセスリスト完全準拠。Okasaki スキュー二分木フォレスト構造、最悪計算量 O(1) cons/car/cdr、O(log n) list-ref/list-set/list-ref/update、全 28 cxr 複合アクセサ、相互変換完備 ([Issue #854](issues/closed/0500-0999/854-implement-srfi-101-purely-functional-random-access-lists.md)) |
| **SRFI 111** | `(scheme box)` | Boxes (単一要素可変セル: `box`, `box?`, `unbox`, `set-box!`) | **◎** | [lib/box.scm](../lib/core/box.scm)<br>[lib/srfi/111.sld](../lib/srfi/111.sld)<br>[lib/scheme/box.sld](../lib/scheme/box.sld) | R7RS-large Red Edition / SRFI 111 ボックス完全準拠。専用可変セル型・述語・アクセサ・ミューテータ完備 ([Issue #663](issues/closed/0500-0999/663-implement-srfi-111-boxes.md)) |
| **SRFI 113** | `(scheme set)` | Sets and Bags (集合・マルチセット) | **◎** | [lib/set.scm](../lib/core/set.scm)<br>[lib/srfi/113.sld](../lib/srfi/113.sld)<br>[lib/scheme/set.sld](../lib/scheme/set.sld) | R7RS-large Red Edition / SRFI 113 集合・マルチセット完全準拠。比較器駆動 `<set>` / `<bag>`、集合代数演算（和・積・差・対称差）、多重度管理完備 ([Issue #702](issues/closed/0500-0999/702-implement-srfi-113-sets-and-bags.md)) |
| **SRFI 116** | `(scheme ilist)` | Immutable Pairs and Lists (不変ペア・不変リスト) | **◎** | [lib/ilist.scm](../lib/core/ilist.scm)<br>[lib/srfi/116.sld](../lib/srfi/116.sld)<br>[lib/scheme/ilist.sld](../lib/scheme/ilist.sld) | R7RS-large Red Edition / SRFI 116 不変ペア・不変リスト完全準拠。`ipair`, `ilist`, 全 28 `ic*r`, 高階畳み込み・写像・探索・木変換・比較器統合完備 ([Issue #710](issues/closed/0500-0999/710-implement-srfi-116-immutable-lists-and-srfi-134-immutable-deques.md)) |
| **SRFI 117** | `(scheme list-queue)` | Queues based on Lists (リストベースキュー / tconc) | **◎** | [lib/list-queue.scm](../lib/core/list-queue.scm)<br>[lib/srfi/117.sld](../lib/srfi/117.sld)<br>[lib/scheme/list-queue.sld](../lib/scheme/list-queue.sld) | R7RS-large Red Edition / SRFI 117 リストキュー完全準拠。O(1) 両端追加・先頭削除、unfold、連結、写像完備 ([Issue #707](issues/closed/0500-0999/707-implement-srfi-117-list-queues-and-srfi-127-lazy-sequences.md)) |
| **SRFI 121** | `(scheme generator)` | Generators (基本ジェネレータ・イテレータ) | **◎** | [lib/generator.scm](../lib/core/generator.scm)<br>[lib/srfi/121.sld](../lib/srfi/121.sld)<br>[lib/scheme/generator.sld](../lib/scheme/generator.sld) | R7RS-large Red Edition / SRFI 121 ジェネレータ完全準拠。`make-coroutine-generator`, コンストラクタ, コンビネータ (`gmap`, `gfilter`, `gcombine` 等), コンシューマ完備 ([Issue #704](issues/closed/0500-0999/704-implement-srfi-158-generators-and-accumulators.md)) |
| **SRFI 124** | `(scheme ephemeron)` | Ephemerons (弱参照ペア・GC 協調) | **◎** | [lib/ephemeron.scm](../lib/core/ephemeron.scm)<br>[lib/srfi/124.sld](../lib/srfi/124.sld)<br>[lib/scheme/ephemeron.sld](../lib/scheme/ephemeron.sld) | R7RS-large Red Edition / SRFI 124 エフェメロン完全準拠。2-Space コピー GC および世代別 Cheney スキャンと連動する不動点解決弱参照、`make-ephemeron`, `ephemeron?`, `ephemeron-broken?`, `ephemeron-key`, `ephemeron-datum`, `reference-barrier` 完備 ([Issue #856](issues/closed/0500-0999/856-implement-srfi-124-ephemerons-and-gc-coordination.md)) |
| **SRFI 125** | `(scheme hash-table)` | Intermediate Hash Tables (ハッシュテーブル) | **◎** | [lib/hashtable.scm](../lib/core/hashtable.scm)<br>[lib/srfi/125.sld](../lib/srfi/125.sld)<br>[lib/scheme/hash-table.sld](../lib/scheme/hash-table.sld) | R7RS-large / SRFI 125 互換ハッシュテーブル。24-bit 決定論的素数モジュラス、動的リハッシュ、多値 pop!、述語・アクセサ・反復・比較完備 ([Issue #649](issues/closed/0500-0999/649-implement-r7rs-hash-table-api.md)) |
| **SRFI 127** | `(scheme lseq)` | Lazy Sequences (遅延リスト lseq) | **◎** | [lib/lseq.scm](../lib/core/lseq.scm)<br>[lib/srfi/127.sld](../lib/srfi/127.sld)<br>[lib/scheme/lseq.sld](../lib/scheme/lseq.sld) | R7RS-large Red Edition / SRFI 127 遅延リスト完全準拠。`generator->lseq`, オンデマンド実体化・メモ化、写像・フィルタ・探索完備 ([Issue #707](issues/closed/0500-0999/707-implement-srfi-117-list-queues-and-srfi-127-lazy-sequences.md)) |
| **SRFI 128** | `(scheme comparator)` | Comparators (比較器) | **◎** | [lib/comparator.scm](../lib/core/comparator.scm)<br>[lib/srfi/128.sld](../lib/srfi/128.sld)<br>[lib/scheme/comparator.sld](../lib/scheme/comparator.sld) | R7RS-large Red Edition / SRFI 128 第一級比較器完全準拠。標準型比較器、複合比較器 (`pair`/`list`/`vector`)、`default-comparator`（SRFI 88 キーワード組込みランク 9・`vector?` より登録レコード比較器優先・SRFI 209 `<enum>`/`<enum-set>`・SRFI 222 `<compound>`・深さ制限ネストハッシュ・重複抑止＆上限 128 ガード対応）、`=?`/`<?`/`comparator-if<=>` 完備 ([Issue #701](issues/closed/0500-0999/701-implement-srfi-128-comparators.md), [Issue #1221](issues/closed/1000-1499/1221-extend-srfi-128-default-comparator-for-new-srfi-types.md)) |
| **SRFI 132** | `(scheme sort)` | Sort Libraries (ソート・マージアルゴリズム) | **◎** | [lib/sort.scm](../lib/core/sort.scm)<br>[lib/srfi/132.sld](../lib/srfi/132.sld)<br>[lib/scheme/sort.sld](../lib/scheme/sort.sld) | R7RS-large / SRFI 132 安定ソート・マージ完全準拠。`list-sort`, `list-sort!`, `vector-sort`, `vector-sort!`, `list-merge`, `vector-merge`, `list-sorted?`, `vector-sorted?` ([Issue #655](issues/closed/0500-0999/655-implement-r7rs-list-and-vector-sort-procedures.md)) |
| **SRFI 133** | `(scheme vector)` | Vectors (高機能ベクタ操作) | **◎** | [lib/vector.scm](../lib/core/vector.scm)<br>[lib/srfi/133.sld](../lib/srfi/133.sld)<br>[lib/scheme/vector.sld](../lib/scheme/vector.sld) | R7RS-large Red Edition / SRFI 133 ベクタ包括ライブラリ完全準拠。unfold/fold、複数ベクタ並列写像、二分探索 (vector-binary-search)、インプレース反転・スライスコピー、分割・累積和完備 ([Issue #853](issues/closed/0500-0999/853-implement-srfi-133-vector-library-and-scheme-vector-module.md)) |
| **SRFI 134** | `(scheme ideque)` | Immutable Deques (不変両端キュー) | **◎** | [lib/ideque.scm](../lib/core/ideque.scm)<br>[lib/srfi/134.sld](../lib/srfi/134.sld)<br>[lib/scheme/ideque.sld](../lib/scheme/ideque.sld) | R7RS-large Red Edition / SRFI 134 不変両端キュー完全準拠。両端追加・削除、スライス、unfold、写像・畳み込み・ジェネレータ変換完備 ([Issue #710](issues/closed/0500-0999/710-implement-srfi-116-immutable-lists-and-srfi-134-immutable-deques.md)) |
| **SRFI 135** | `(scheme text)` | Immutable Texts (不変テキスト) | **◎** | [lib/text.scm](../lib/core/text.scm)<br>[lib/srfi/135.sld](../lib/srfi/135.sld)<br>[lib/scheme/text.sld](../lib/scheme/text.sld) | R7RS-large Red Edition / SRFI 135 不変テキスト完全準拠。Rope・スライス構造共有、O(1) 長さ・スライス、82種API、UTF-8/UTF-16変換完備 ([Issue #855](issues/closed/0500-0999/855-implement-srfi-135-immutable-texts.md)) |

---

### 2.2 Tangerine Edition (数値計算・低レベル・データ構造: Numerics & Low-level)

2019 年に正式策定された第 2 の R7RS-large 仕様であり、数値計算・ビット演算・低レベル操作・拡張データ構造に関する **全 10 ライブラリ** および **完全な数値塔 (Numeric Tower)** 要件を規定する。

| 仕様番号 / SRFI | ライブラリ識別子 | 名称・対象機能 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :--- | :---: | :--- | :--- |
| **SRFI 115** | `(scheme regex)` | Scheme Regular Expressions (正規表現 SRE) | **◎** | #860 | S 式ベースの正規表現 (SRE) パーサ、CPS バックトラックマッチャー、キャプチャ、および高水準置換・分割 API |
| **SRFI 141** | `(scheme division)` | Integer Division (6 モードの整数除算) | **◎** | [lib/math.scm](../lib/core/math.scm)<br>[lib/srfi/141.sld](../lib/srfi/141.sld)<br>[lib/scheme/division.sld](../lib/scheme/division.sld) | R7RS-large Tangerine Edition / SRFI 141 整数除算全 6 モード完備 (floor, truncate, ceiling, round, euclidean, centered) の除算・剰余・多値除算 ([Issue #662](issues/closed/0500-0999/662-implement-srfi-141-integer-division.md)) |
| **SRFI 143** | `(scheme fixnum)` | Fixnums (Fixnum 専用演算) | **◎** | [lib/fixnum.scm](../lib/core/fixnum.scm)<br>[lib/srfi/143.sld](../lib/srfi/143.sld)<br>[lib/scheme/fixnum.sld](../lib/scheme/fixnum.sld) | R7RS-large Tangerine Edition / SRFI 143 Fixnum 演算全 47 手続き + 3 定数完備 ([Issue #858](issues/closed/0500-0999/858-implement-srfi-143-fixnums-and-scheme-fixnum.md)) |
| **SRFI 144** | `(scheme flonum)` | Flonums (浮動小数点数演算) | **◎** | [lib/core/flonum.scm](../lib/core/flonum.scm)<br>[lib/srfi/144.sld](../lib/srfi/144.sld)<br>[lib/scheme/flonum.sld](../lib/scheme/flonum.sld) | R7RS-large Tangerine Edition / SRFI 144 浮動小数点数演算 全 123 識別子完備（数学定数 39 + 実装定数 6 + 手続き 78、`fl+*`, `flgamma`, `flfirst-bessel`, `flerf` 等含む）([Issue #1152](issues/closed/1000-1499/1152-implement-srfi-144-flonums-and-scheme-flonum.md)) |
| **SRFI 146** | `(scheme mapping)`<br>`(scheme mapping hash)` | Mappings (不変マップ: 順序付き & ハッシュベース) | **◎** | [lib/mapping.scm](../lib/core/mapping.scm)<br>[lib/srfi/146.sld](../lib/srfi/146.sld)<br>[lib/srfi/146/hash.sld](../lib/srfi/146/hash.sld)<br>[lib/scheme/mapping.sld](../lib/scheme/mapping.sld)<br>[lib/scheme/mapping/hash.sld](../lib/scheme/mapping/hash.sld) | R7RS-large Tangerine Edition / SRFI 146 不変マッピング完全準拠。順序付き不変辞書 (`mapping`) およびハッシュベース不変辞書 (`hashmap`) の生成・検索・関数型更新・分割結合・範囲検索・集合演算・比較器統合完備 ([Issue #709](issues/closed/0500-0999/709-implement-srfi-146-immutable-mappings.md)) |
| **SRFI 151** | `(scheme bitwise)` | Bitwise Operations (ビット演算) | **◎** | [lib/bitwise.scm](../lib/core/bitwise.scm)<br>[lib/srfi/151.sld](../lib/srfi/151.sld)<br>[lib/scheme/bitwise.sld](../lib/scheme/bitwise.sld) | R7RS-large Tangerine Edition / SRFI 151 ビット演算 60 手続き完備 ([Issue #857](issues/closed/0500-0999/857-implement-srfi-151-bitwise-operations-and-scheme-bitwise.md)) |
| **SRFI 158** | `(scheme generator)` | Generators and Accumulators (ジェネレータ・アキュムレータ) | **◎** | [lib/generator.scm](../lib/core/generator.scm)<br>[lib/srfi/158.sld](../lib/srfi/158.sld)<br>[lib/scheme/generator.sld](../lib/scheme/generator.sld) | R7RS-large Tangerine Edition / SRFI 158 ジェネレータ・アキュムレータ完全準拠。SRFI 121 全機能に加え `gflatten`, `ggroup`, `gmerge`, `generator-map->list`, 各種 Accumulator 完備 ([Issue #704](issues/closed/0500-0999/704-implement-srfi-158-generators-and-accumulators.md)) |
| **SRFI 159** | `(scheme show)`<br>`(scheme show base)`<br>`(scheme show color)`<br>`(scheme show columnar)`<br>`(scheme show unicode)` | Combinator Formatting (コンビネータ書式化出力) | **◎** | [lib/show.scm](../lib/core/show.scm)<br>[lib/show_color.scm](../lib/core/show_color.scm)<br>[lib/show_columnar.scm](../lib/core/show_columnar.scm)<br>[lib/show_unicode.scm](../lib/core/show_unicode.scm)<br>[lib/srfi/159.sld](../lib/srfi/159.sld)<br>[lib/scheme/show.sld](../lib/scheme/show.sld) | R7RS-large Tangerine Edition / SRFI 159 全 64 識別子・10 モジュール（`base`, `color`, `columnar`, `unicode`, 統合親）完備。`fn`/`with`/`with!` 状態モナド、循環検出 `written`/`pretty`、数値/SI/カラム/Unicode 幅/ANSI ネスト対応 ([Issue #1153](issues/closed/1000-1499/1153-implement-srfi-159-combinator-formatting-and-scheme-show.md)) |
| **SRFI 160** | `(scheme vector @)` | Homogeneous numeric vectors (u8, s8, u16 等の型付きベクタ) | **◎** | [lib/core/homovector.scm](../lib/core/homovector.scm)<br>[lib/srfi/160.sld](../lib/srfi/160.sld)<br>[lib/srfi/160/base.sld](../lib/srfi/160/base.sld)<br>[lib/scheme/vector/base.sld](../lib/scheme/vector/base.sld) | R7RS-large Tangerine Edition / SRFI 160 全 12 型（`u8, s8, u16, s16, u32, s32, u64, s64, f32, f64, c64, c128`）× 57 識別子（684 識別子）＋ `base`（108 識別子）＋ 27 公開ライブラリ完備。`u8vector`==`bytevector`、他 11 型は互いに素なパック済みレコード、IEEE 754 Binary32/64 直接変換・SRFI 128 比較器対応 ([Issue #1154](issues/closed/1000-1499/1154-implement-srfi-160-homogeneous-numeric-vectors.md)) |
| **R6RS / WG2** | `(scheme bytevector)` | R6RS Bytevector Operations (包括的バイトベクタ操作) | **◎** | [lib/core/bytevector_r6rs.scm](../lib/core/bytevector_r6rs.scm)<br>[lib/scheme/bytevector.sld](../lib/scheme/bytevector.sld) | `endianness`, `native-endianness`, `s8`/`u16`/`s16`/`u32`/`s32`/`u64`/`s64`/`uint`/`sint` エンディアン指定数値読み書き・`u8-list` 変換完備 ([Issue #1118](issues/closed/1000-1499/1118-implement-srfi-207-bytestrings-and-scheme-bytevector.md)) |
| **Tangerine Tower** | - | R6RS 準拠完全数値塔 (Full Numeric Tower) | **◎** | [lib/bignum.scm](../lib/core/bignum.scm)<br>[lib/math.scm](../lib/core/math.scm)<br>[lib/predicates.scm](../lib/core/predicates.scm)<br>[lib/reader.scm](../lib/core/reader.scm)<br>[proteus/lir/129_lir_primitives.scm](../src/lir/129_lir_primitives.scm) | Fixnum (62-bit) / Bignum (2^30 基数任意長整数) / Ratnum (任意長有理数) / Flonum / Complex の完全数値塔。演算オーバーフロー時の自動昇格・降格、S式リーダ/プリンタ、`exact-integer?` 完備 ([Issue #832](issues/closed/0500-0999/832-implement-pure-scheme-bignum-and-ieee-754-conversion-libraries.md), [Issue #861](issues/closed/0500-0999/861-integrate-bignum-arithmetic-into-native-aot-compiler-and-runtime.md)) |
| **SRFI 138** | - | Compiling Scheme Programs (コンパイル規約) | **◎** | [compiler/driver.scm](../src/driver/driver.scm) | AOT 静的コンパイル・バッチ処理に完全適合 |
| **SRFI 179** | - | Nonempty Intervals and Arrays (多次元配列) | **◎** | [lib/core/array.scm](../lib/core/array.scm)<br>[lib/srfi/179.sld](../lib/srfi/179.sld) | 任意次元の多次元配列・間隔演算・ストレージクラス（`tests/srfi/test_srfi_179.scm` 52/52 PASS）([Issue #1155](issues/closed/1000-1499/1155-implement-srfi-179-nonempty-intervals-and-arrays.md), [Issue #1211](issues/closed/1000-1499/1211-fix-srfi-179-library-import-and-cng-aot-segfault.md)) |

---

### 2.3 Yellow Docket (マクロ・構文拡張・メタプログラミング: Macros & Syntax)

R7RS-large Yellow Docket は、高度なマクロ展開器、構文制御、多値構文、およびメタプログラミング機能の標準化を担うドケットである。

| 仕様番号 / SRFI | 名称・対象機能 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **SRFI 8** | `(srfi 8)` RECEIVE (多値受け取り構文: `receive`) | **◎** | [Pass 029](../src/frontends/scheme/029_desugar_dynamic.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm)<br>[lib/srfi/8.sld](../lib/srfi/8.sld) | `call-with-values` への多値脱糖完全サポート ([Issue #859](issues/closed/0500-0999/859-implement-yellow-docket-macros-srfi-8-26-31-2-and-61.md)) |
| **SRFI 26** | `(srfi 26)` Notation for Specializing Parameters (`cut`, `cute`) | **◎** | [Pass 028](../src/frontends/scheme/028_desugar_bindings.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm)<br>[lib/srfi/26.sld](../lib/srfi/26.sld) | スロット `<>`、レスト `<...>` 部分適用および `cute` 即時評価脱糖完全準拠 ([Issue #859](issues/closed/0500-0999/859-implement-yellow-docket-macros-srfi-8-26-31-2-and-61.md)) |
| **SRFI 31** | `(srfi 31)` Special form REC for recursive evaluation (`rec`) | **◎** | [Pass 028](../src/frontends/scheme/028_desugar_bindings.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm)<br>[lib/srfi/31.sld](../lib/srfi/31.sld) | 自己再帰式束縛構文 (`(rec (f x) ...)` / `(rec name val)`)。`letrec` への完全脱糖 ([Issue #859](issues/closed/0500-0999/859-implement-yellow-docket-macros-srfi-8-26-31-2-and-61.md)) |
| **SRFI 61** | `(srfi 61)` A more general `cond` clause (一般化 cond ガード) | **◎** | [Pass 027](../src/frontends/scheme/027_desugar_conditionals.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm)<br>[lib/srfi/61.sld](../lib/srfi/61.sld) | `(<generator> <guard> => <receiver>)` 一般化ガード節の多値・単値完全脱糖 ([Issue #859](issues/closed/0500-0999/859-implement-yellow-docket-macros-srfi-8-26-31-2-and-61.md)) |
| **SRFI 139** | Syntax Parameters (`define-syntax-parameter`, `syntax-parameterize`) | **◎** | [lib/core/eval.scm](../lib/core/eval.scm)<br>[lib/srfi/139.sld](../lib/srfi/139.sld) | レキシカルに再束縛可能な構文パラメータ（`tests/srfi/test_srfi_139.scm`）([Issue #1156](issues/closed/1000-1499/1156-implement-srfi-139-syntax-parameters.md), [Issue #1212](issues/closed/1000-1499/1212-support-srfi-139-syntax-parameters-in-aot-and-engine-fallbacks.md)) |
| **SRFI 188** | Splicing `let-syntax` and `letrec-syntax` | **◎** | [Pass 020](../src/frontends/scheme/020_macro_expander.scm)<br>[lib/core/eval.scm](../lib/core/eval.scm)<br>[lib/srfi/188.sld](../lib/srfi/188.sld) | 定義文脈で内部定義をスプライシング展開する局所マクロ構文（`tests/srfi/test_srfi_188.scm` 11/11 PASS across 4 modes）([Issue #1157](issues/closed/1000-1499/1157-implement-srfi-188-splicing-let-syntax.md), [Issue #1214](issues/closed/1000-1499/1214-align-engine-fallback-syntax-lists-for-srfi-89-188-212.md)) |
| **SRFI 210** | Procedures and syntax for multiple values | **◎** | [lib/core/mv_srfi210.scm](../lib/core/mv_srfi210.scm)<br>[lib/srfi/210.sld](../lib/srfi/210.sld) | `apply/mv`, `call/mv`, `list/mv`, `vector/mv`, `box/mv`, `value/mv`, `coarity`, `set!-values`, `with-values`, `case-receive`, `bind/mv` 等の多値拡張手続き・構文群（`tests/srfi/test_srfi_210.scm` 27/27 PASS across 4 modes）([Issue #1158](issues/closed/1000-1499/1158-implement-srfi-210-procedures-and-syntax-for-multiple-values.md)) |
| **SRFI 212** | Identifier Aliasing (`alias`) | **◎** | [Pass 020](../src/frontends/scheme/020_macro_expander.scm)<br>[lib/core/eval.scm](../lib/core/eval.scm)<br>[lib/srfi/212.sld](../lib/srfi/212.sld) | 識別子エイリアス束縛構文（`eval_in_language.scm`, `bytecode_compiler.scm`, `compile_and_go.scm`, `jit.scm`, `tests/srfi/test_srfi_212.scm` 8/8 PASS across 4 modes）([Issue #1159](issues/closed/1000-1499/1159-implement-srfi-212-identifier-aliasing.md), [Issue #1214](issues/closed/1000-1499/1214-align-engine-fallback-syntax-lists-for-srfi-89-188-212.md)) |
| **SRFI 213** | Identifier Properties | **◎** | [lib/core/id_props.scm](../lib/core/id_props.scm)<br>[lib/srfi/213.sld](../lib/srfi/213.sld) | 識別子プロパティ登録・参照メタ構文（`tests/srfi/test_srfi_213.scm` 18/18 PASS across 4 modes）([Issue #1160](issues/closed/1000-1499/1160-implement-srfi-213-identifier-properties.md)) |
| **SRFI 219** | Define higher-order lambda (`(define ((f x) y) ...)`) | **◎** | [Pass 028](../src/frontends/scheme/028_desugar_bindings.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | カリー化手続き定義の短縮記法。Pass 028/030 で完全脱糖サポート済 ([Issue #592](issues/closed/0500-0999/592-implement-r7rs-internal-definition-desugaring.md)) |
| **R6RS Syntax** | `syntax-case` & `syntax` | **×** | - | 低レベルパターン照合・手続き型衛生マクロシステム（現行 Proteus は `syntax-rules` 完備型） |

---

### 2.4 Orange / Hypnos Docket (拡張データ型・フォーマット・入出力: Advanced Data Types, Formatting & I/O)

R7RS-large の Orange Docket および Hypnos Docket で審議・策定が進められているポータブルな高度データ型・フォーマット・入出力仕様である。

| 仕様番号 / SRFI | 名称・対象機能 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **SRFI 48** | Intermediate Format Strings (中級フォーマット: `format`) | **◎** | [lib/format.scm](../lib/core/format.scm)<br>[lib/srfi/48.sld](../lib/srfi/48.sld)<br>[lib/scheme/format.sld](../lib/scheme/format.sld) | `~a`, `~s`, `~%`, `~d`, `~x`, `~o`, `~b`, `~c`, `~w`, `~y`, `~?`, `~F`, `~t`, `~&`, `~_`, `~h` 中級書式指定子完備 ([Issue #864](issues/closed/0500-0999/864-implement-srfi-48-intermediate-format-strings.md)) |
| **SRFI 166** | Monadic / Combinator Formatting | **◎** | [lib/core/show_srfi166.scm](../lib/core/show_srfi166.scm)<br>[lib/srfi/166.sld](../lib/srfi/166.sld)<br>[lib/srfi/166/](../lib/srfi/166/) | SRFI 159 SSOT 再輸出＋SRFI 166 拡張（`base, color, columnar, unicode, pretty, show` サブライブラリ、`tests/srfi/test_srfi_166.scm` 28/28 PASS across 4 modes）([Issue #1161](issues/closed/1000-1499/1161-implement-srfi-166-monadic-combinator-formatting.md)) |
| **SRFI 175** | ASCII Character Library | **◎** | [lib/char.scm](../lib/core/char.scm) | ASCII コードポイント検査・分類述語群完備 ([Issue #612](issues/closed/0500-0999/612-implement-r7rs-char-ascii-predicates-and-conversions.md)) |
| **SRFI 178** | Bitvectors (ビットベクタ) | **◎** | [lib/core/bitvector.scm](../lib/core/bitvector.scm)<br>[lib/srfi/178.sld](../lib/srfi/178.sld) | 1 ビット単位の論理配列型およびビットフィールド走査演算（`tests/srfi/test_srfi_178.scm` 57/57 PASS across 4 modes）([Issue #1162](issues/closed/1000-1499/1162-implement-srfi-178-bitvectors.md)) |
| **SRFI 180** | JSON (JSON パース・シリアライズ) | **◎** | [lib/json.scm](../lib/core/json.scm)<br>[lib/srfi/180.sld](../lib/srfi/180.sld)<br>[lib/scheme/json.sld](../lib/scheme/json.sld) | RFC 8259 準拠 JSON パーサ・ジェネレータ・シリアライザ完備 ([Issue #862](issues/closed/0500-0999/862-implement-srfi-180-json-parser-and-serializer.md)) |
| **SRFI 189** | Maybe and Either: optional values and error containers | **◎** | [lib/maybe.scm](../lib/core/maybe.scm)<br>[lib/srfi/189.sld](../lib/srfi/189.sld)<br>[lib/scheme/maybe.sld](../lib/scheme/maybe.sld) | `Just`/`Nothing`, `Right`/`Left` 排他レコード直和型・多値ペイロード・全プロトコル変換・モナド合成・3値論理完備 ([Issue #865](issues/closed/0500-0999/865-implement-srfi-189-maybe-and-either-optional-containers.md)) |
| **SRFI 190** | Coroutine Generators | **◎** | [lib/core/generator.scm](../lib/core/generator.scm)<br>[lib/srfi/190.sld](../lib/srfi/190.sld) | 既存 `make-coroutine-generator` を SSOT として再利用し、`coroutine-generator` / `define-coroutine-generator` / `yield` を提供（`tests/srfi/test_srfi_190.scm` 31/31 PASS across 4 modes）([Issue #1163](issues/closed/1000-1499/1163-implement-srfi-190-coroutine-generators.md)) |
| **SRFI 196** | Range Objects (範囲オブジェクト) | **◎** | [lib/core/range.scm](../lib/core/range.scm)<br>[lib/srfi/196.sld](../lib/srfi/196.sld) | `<range>` レコード型・`complexity` 閾値付き $O(1)$ インデクサ合成・`range-append` 二分探索ディスパッチ・全 43 手続き完備（`tests/srfi/test_srfi_196.scm` 70/70 PASS across 4 modes）([Issue #1164](issues/closed/1000-1499/1164-implement-srfi-196-range-objects.md)) |
| **SRFI 207** | Bytestrings (バイト文字列) | **◎** | [lib/core/bytestring.scm](../lib/core/bytestring.scm)<br>[lib/srfi/207.sld](../lib/srfi/207.sld) | `O(n)` バイトベクタ文字列操作・比較・検索・分割・結合・Hex/RFC 4648 Base64・`bytestring-error?` 完備 ([Issue #1118](issues/closed/1000-1499/1118-implement-srfi-207-bytestrings-and-scheme-bytevector.md)) |
| **SRFI 209** | Enums and Enum Sets (列挙型・列挙集合) | **◎** | [lib/core/enum.scm](../lib/core/enum.scm)<br>[lib/srfi/209.sld](../lib/srfi/209.sld) | `<enum-type>` / `<enum>` / `<enum-set>` レコード型・任意長 `bytevector` ビット集合演算・SRFI 128 比較器連携・`define-enum` / `define-enumeration` マクロ（公開 77 シンボル、`tests/srfi/test_srfi_209.scm` 80/80 PASS across 4 modes）([Issue #1165](issues/closed/1000-1499/1165-implement-srfi-209-enums-and-enum-sets.md)) |
| **SRFI 214** | Flexvectors (可変長動的ベクタ) | **◎** | [lib/flexvector.scm](../lib/core/flexvector.scm)<br>[lib/srfi/214.sld](../lib/srfi/214.sld)<br>[lib/scheme/flexvector.sld](../lib/scheme/flexvector.sld) | 動的可変長配列・幾何学的倍加 $O(1)$ 償却挿入削除・探索・高階反復完備 ([Issue #863](issues/closed/0500-0999/863-implement-srfi-214-flexvectors.md)) |
| **SRFI 217** | Integer Sets (整数集合) | **◎** | [lib/core/iset.scm](../lib/core/iset.scm)<br>[lib/srfi/217.sld](../lib/srfi/217.sld) | 永続サイズ付き平衡二分探索木（Adams Split/Join）による符号付き任意精度整数集合・集合代数・区間抽出・カーソル走査（全 68 手続き、`tests/srfi/test_srfi_217.scm` 84/84 PASS across 4 modes）([Issue #1166](issues/closed/1000-1499/1166-implement-srfi-217-integer-sets.md)) |
| **SRFI 222** | Compound Objects (複合オブジェクト) | **◎** | [lib/core/compound.scm](../lib/core/compound.scm)<br>[lib/srfi/222.sld](../lib/srfi/222.sld) | `<compound>` ディスジョイントレコード型・自動平坦化コンストラクタ・非 compound 単一要素扱い規約・公式全 10 手続き完備（`tests/srfi/test_srfi_222.scm` 32/32 PASS across 4 modes）([Issue #1167](issues/closed/1000-1499/1167-implement-srfi-222-compound-objects.md)) |
| **SRFI 223** | Generalized Binary Search (汎用二分探索) | **◎** | [lib/core/bisect.scm](../lib/core/bisect.scm)<br>[lib/srfi/223.sld](../lib/srfi/223.sld) | オーバーフロー安全な中点計算による汎用二分探索・ベクタ特化版・公式全 4 手続き完備（`tests/srfi/test_srfi_223.scm` 29/29 PASS across 4 modes）([Issue #1168](issues/closed/1000-1499/1168-implement-srfi-223-generalized-binary-search.md)) |
| **SRFI 224** | Integer Mappings (整数マップ) | **◎** | [lib/core/fxmapping.scm](../lib/core/fxmapping.scm)<br>[lib/srfi/224.sld](../lib/srfi/224.sld) | 永続サイズ付き平衡二分探索木（Adams Split/Join）による整数キー連想マップ・SRFI 128 比較器連携・`/combinator` 集合演算・区間抽出・`fxmapping-split`・昇順/降順ジェネレータ（全 67 手続き、`tests/srfi/test_srfi_224.scm` 83/83 PASS across 4 modes）([Issue #1169](issues/closed/1000-1499/1169-implement-srfi-224-integer-mappings.md)) |
| **SRFI 225** | Generic Dictionary Operations (汎用辞書インターフェース) | **◎** | [lib/core/dictionary.scm](../lib/core/dictionary.scm)<br>[lib/srfi/225.sld](../lib/srfi/225.sld) | センチネルシンボル識別子による AOT 安全 DTO ディスパッチ（`make-dto`）・デフォルト導出機構・組込み DTO（`{eq,eqv,equal}-alist-dto` / `hash-table-dto` / `fxmapping-dto` / `mapping-dto` / `hashmap-dto`、全 44 シンボル、`tests/srfi/test_srfi_225.scm`）([Issue #1170](issues/closed/1000-1499/1170-implement-srfi-225-generic-dictionary-operations.md), [Issue #1222](issues/closed/1000-1499/1222-add-srfi-146-mapping-dto-adapters-to-srfi-225-dictionaries.md)) |
| **SRFI 228** | Composing Comparators (合成比較器) | **◎** | [lib/core/comparator_srfi228.scm](../lib/core/comparator_srfi228.scm)<br>[lib/srfi/228.sld](../lib/srfi/228.sld) | SRFI 128 基盤上のラッパー・直積（辞書式）・直和・単位元/零元比較器・公式全 5 シンボル完備（`tests/srfi/test_srfi_228.scm` 37/37 PASS across 4 modes）([Issue #1171](issues/closed/1000-1499/1171-implement-srfi-228-composing-comparators.md)) |

---

### 2.5 実践的・基盤的 SRFI (システム連携・並行処理・テスト・互換性)

| 仕様番号 / SRFI | 名称・対象機能 | ステータス | 内部実装ファイル | 備考・技術仕様 |
| :--- | :--- | :---: | :--- | :--- |
| **SRFI 0** | Feature-based conditional expansion (`cond-expand`) | **◎** | [Pass 010](../src/frontends/scheme/010_library.scm) | R7RS-small §4.2.1 に正式採択。プラットフォーム機能判定 |
| **SRFI 2** | `(srfi 2)` AND-LET* (条件付き束縛構文) | **◎** | [Pass 027](../src/frontends/scheme/027_desugar_conditionals.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm)<br>[lib/srfi/2.sld](../lib/srfi/2.sld) | `and-let*` 短絡束縛連鎖の完全脱糖 ([Issue #859](issues/closed/0500-0999/859-implement-yellow-docket-macros-srfi-8-26-31-2-and-61.md)) |
| **SRFI 6** | Basic String Ports | **◎** | [lib/port.scm](../lib/core/port.scm) | R7RS-small §6.13.1 に正式採択。`open-input-string`, `open-output-string`, `get-output-string` 完備 |
| **SRFI 9** | Defining Record Types (`define-record-type`) | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm)<br>[lib/srfi/9.sld](../lib/srfi/9.sld) | R7RS-small §5.5 に正式採択。完全サポート ([Issue #549](issues/closed/0500-0999/549-implement-r7rs-define-record-type-macro.md), [Issue #824](issues/closed/0500-0999/824-support-first-class-source-span-and-ast-metadata-in-nanopass.md)) |
| **SRFI 11** | Syntax for multiple values (`let-values`, `let*-values`) | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | R7RS-small §4.2.2 に正式採択。完全サポート ([Issue #538](issues/closed/0500-0999/538-implement-r7rs-multiple-values-call-with-values.md)) |
| **SRFI 16** | Syntax for procedures of variable arity (`case-lambda`) | **◎** | [Pass 028](../src/frontends/scheme/028_desugar_bindings.scm) | R7RS-small §4.2.9 に正式採択。完全サポート ([Issue #609](issues/closed/0500-0999/609-implement-r7rs-case-lambda-syntax.md)) |
| **SRFI 18 / 226**| Multithreading & Concurrency (スレッド・並行制御) | **◎** | [lib/core/green_thread.scm](../lib/core/green_thread.scm)<br>[lib/srfi/18.sld](../lib/srfi/18.sld)<br>[lib/proteus/synapse/](../lib/proteus/synapse/) | SRFI 18 互換 M:1 グリーンスレッド（`call/cc` ファイバ・タスクローカル動的状態分離・`epoll` `-EAGAIN` 自動パーク・`mutex`）＋ Synapse M:N 並行性ランタイム ([Issue #1120](issues/closed/1000-1499/1120-implement-srfi-18-m1-green-threads-and-task-local-dynamic-state.md)) |
| **SRFI 19** | Time Data Types and Procedures (UTC/Date) | **◎** | [lib/core/time_srfi19.scm](../lib/core/time_srfi19.scm)<br>[lib/srfi/19.sld](../lib/srfi/19.sld) | UTC/Monotonic/Duration、`make-date`/`time-utc->date`/`date->time-utc`、RFC 9110 IMF-fixdate ＆ ISO-8601 `date->string`/`string->date` 完備 ([Issue #1119](issues/closed/1000-1499/1119-implement-srfi-19-utc-time-srfi-27-random-and-m1-http-example.md)) |
| **SRFI 23** | Error reporting mechanism (`error`) | **◎** | [Pass 030](../src/frontends/scheme/030_desugar.scm) | R7RS-small §6.11 に正式採択。例外送出 |
| **SRFI 27** | Sources of Random Bits (擬似乱数生成器) | **◎** | [lib/core/random.scm](../lib/core/random.scm)<br>[lib/srfi/27.sld](../lib/srfi/27.sld)<br>[lib/posix.scm](../lib/core/posix.scm) | Linux `getrandom` (x86-64: `318`, AArch64: `278`) 連携 CSPRNG シード・`default-random-source`・`random-integer`/`random-real` 完備 ([Issue #1119](issues/closed/1000-1499/1119-implement-srfi-19-utc-time-srfi-27-random-and-m1-http-example.md)) |
| **SRFI 28** | Basic Format Strings (基本文字列フォーマット) | **◎** | [lib/format.scm](../lib/core/format.scm)<br>[lib/srfi/28.sld](../lib/srfi/28.sld)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm) | 基本フォーマット文字列 API 完全準拠。`~a`/`~A` (display), `~s`/`~S` (write), `~%` (newline), `~~` (チルダ文字)。静的脱糖インライン展開および `case-lambda` による第一級オブジェクト・引数過不足厳格検証 ([Issue #654](issues/closed/0500-0999/654-implement-srfi-28-basic-format-string.md)) |
| **SRFI 34** | Exception Handling for Programs (`with-exception-handler`, `raise`) | **◎** | [lib/exception.scm](../lib/core/exception.scm) | R7RS-small §6.11 に正式採択。完全準拠 |
| **SRFI 35** | Exception Conditions | **◎** | [lib/core/condition.scm](../lib/core/condition.scm)<br>[lib/srfi/35.sld](../lib/srfi/35.sld) | 単一継承コンディション型階層・複合コンディション（平坦化/左優先抽出）・標準型群（`&condition` / `&message` / `&serious` / `&error`）・`define-condition-type` / `condition` マクロ（公開 18 シンボル + 内部ヘルパ 2、`tests/srfi/test_srfi_35.scm`）。R7RS §6.11 双方向統合（`error` / `read-error` / `file-error` ↔ SRFI 35 `&error` / `&message`・`error-object?` ブリッジ）([Issue #1172](issues/closed/1000-1499/1172-implement-srfi-35-exception-conditions.md), [Issue #1220](issues/closed/1000-1499/1220-integrate-srfi-35-conditions-with-r7rs-exception-objects.md)) |
| **SRFI 38** | External Representation for Data With Shared Structure (`write/ss`) | **◎** | [lib/printer.scm](../lib/core/printer.scm) | R7RS-small §6.13.3 (`write-shared`) に正式採択。循環・共有参照表記 (`#1=`, `#1#`) 完全対応 ([Issue #656](issues/closed/0500-0999/656-implement-r7rs-write-simple-and-write-shared.md)) |
| **SRFI 39** | Parameter objects (`make-parameter`, `parameterize`) | **◎** | [lib/parameter.scm](../lib/core/parameter.scm) | R7RS-small §4.2.6 に正式採択。完全サポート ([Issue #537](issues/closed/0500-0999/537-implement-r7rs-parameters-and-parameterize.md)) |
| **SRFI 45** | Primitives for Expressing Iterative Lazy Algorithms | **◎** | [lib/promise.scm](../lib/core/promise.scm) | R7RS-small §4.2.5 に正式採択。`delay`, `force`, `delay-force`, `make-promise` 完全準拠 ([Issue #550](issues/closed/0500-0999/550-implement-r7rs-lazy-evaluation-delay-force.md)) |
| **SRFI 60** | Integers as Bits (整数ビット表現・操作) | **◎** | [compiler/primitives.scm](../src/core/primitives.scm) | 62-bit Fixnum ビットマスク演算プリミティブ群 |
| **SRFI 64** | Test Suites API (ユニットテスト標準) | **◎** | [lib/test.scm](../lib/core/test.scm)<br>[lib/srfi/64.sld](../lib/srfi/64.sld) | SRFI 64 ユニットテスト標準 API 完全準拠。テストスイート・グループ・アサーションマクロ群、スキップ・XFAIL、拡張テストランナー完備 ([Issue #819](issues/closed/0500-0999/819-implement-srfi-64-test-suites-library-and-custom-test-runners.md)) |
| **SRFI 78** | Lightweight Testing (軽量テストフレームワーク) | **◎** | [lib/check.scm](../lib/core/check.scm)<br>[lib/srfi/78.sld](../lib/srfi/78.sld) | SRFI 78 軽量テストフレームワーク完全準拠。`check`, `check-ec`、アロー記法 `(=>)`、カスタム等価述語、実行モード切替 (`off`, `summary`, `report-failed`, `report`)、ステータス問い合わせ (`check-passed?`, `check-report`, `check-reset!`)、SRFI 64 テストランナー透過的連携完備 ([Issue #820](issues/closed/0500-0999/820-implement-srfi-78-lightweight-testing-library.md)) |
| **SRFI 69** | Basic Hash Tables (基本ハッシュテーブル) | **◎** | [lib/hashtable.scm](../lib/core/hashtable.scm)<br>[lib/srfi/69.sld](../lib/srfi/69.sld) | 基本ハッシュテーブル API 完全準拠。`make-hash-table`, `hash-table-ref/default`, `hash-table-walk` 等 ([Issue #649](issues/closed/0500-0999/649-implement-r7rs-hash-table-api.md)) |
| **SRFI 88** | Keyword Objects (キーワードオブジェクト `:key`) | **◎** | [lib/core/keyword.scm](../lib/core/keyword.scm)<br>[lib/srfi/88.sld](../lib/srfi/88.sld) | SRFI 88 準拠。64-bit 即値タグ `0x0A` による不変・インターン済み完全ディスジョイント型（`keyword?`, `keyword->string`, `string->keyword`、防御的文字列コピー）、末尾 `:` リーダー・自己評価/`quote`/準クォート降下（単独 `:`・<code>&#124;foo:&#124;</code> はシンボル維持）、`display` / `write` / `write-simple` / `write-shared` 出力、R7RS `(prefix ... foo:)` 互換（`tests/srfi/test_srfi_88.scm` 50/50 PASS across VM/Tiered/Eval/CNG/AOT incl. `-X frozen-modules=off`）([Issue #1173](issues/closed/1000-1499/1173-implement-srfi-88-keyword-objects.md), [Issue #1213](issues/closed/1000-1499/1213-make-srfi-88-keywords-disjoint-from-vectors.md)) |
| **SRFI 89** | Optional Positional and Named Parameters | **◎** | [lib/core/opt_params.scm](../lib/core/opt_params.scm)<br>[lib/srfi/89.sld](../lib/srfi/89.sld) | SRFI 89 準拠。`lambda*` / `define*`、`pos-first` / `named-first` 形式、必須・省略可能位置引数、必須・省略可能名前付き引数、`. rest`、カリー化 `define*`、固定アリティ直接展開高速パス、`let*` 遅延左から右デフォルト評価、`#f`/`'()` 明示渡し保持、CWE-20 展開時・実行時 Fail-Closed バリデーション（`tests/srfi/test_srfi_89.scm` 42/42 PASS across 4 modes）([Issue #1174](issues/closed/1000-1499/1174-implement-srfi-89-optional-positional-and-named-parameters.md)) |
| **SRFI 95** | Sorting and Merging (SLIB ソート・マージ) | **◎** | [lib/sort.scm](../lib/core/sort.scm)<br>[lib/srfi/95.sld](../lib/srfi/95.sld) | SLIB / SRFI 95 互換ソート・マージ API 完全準拠。`sort`, `sort!`, `sorted?`, `merge`, `merge!` ([Issue #655](issues/closed/0500-0999/655-implement-r7rs-list-and-vector-sort-procedures.md)) |
| **SRFI 98** | Environment Variables (`get-environment-variable`) | **◎** | [lib/posix.scm](../lib/core/posix.scm) | R7RS-small §6.14 に正式採択。POSIX `environ` 連携 ([Issue #611](issues/closed/0500-0999/611-implement-r7rs-process-context-environment-variables.md)) |
| **SRFI 106** | Basic Socket Interface (POSIX TCP/IP) | **◎** | [lib/core/socket.scm](../lib/core/socket.scm)<br>[lib/srfi/106.sld](../lib/srfi/106.sld)<br>[lib/posix.scm](../lib/core/posix.scm) | Zero-libc Linux x86-64 / AArch64 直接 syscall ソケット実装（`SOCK_CLOEXEC`・`MSG_NOSIGNAL`・IPv4/IPv6/`/etc/hosts` 解決・共有 FD ポート連携）([Issue #1116](issues/closed/1000-1499/1116-implement-srfi-106-basic-socket-interface-and-tcp-echo-example.md)) |
| **SRFI 145** | Assumptions (`assert`, `assume`) | **◎** | [Pass 020](../src/frontends/scheme/020_macro_expander.scm)<br>[Pass 030](../src/frontends/scheme/030_desugar.scm)<br>[lib/srfi/145.sld](../lib/srfi/145.sld) | SRFI 145 前提表明構文完全準拠。述語真偽値返却、失敗時条件式付きエラー送出 ([Issue #664](issues/closed/0500-0999/664-implement-srfi-145-assumptions.md)) |
| **SRFI 170** | POSIX API (低レベルシステムコール) | **◎** | [lib/core/posix_srfi170.scm](../lib/core/posix_srfi170.scm)<br>[lib/srfi/170.sld](../lib/srfi/170.sld)<br>[lib/posix.scm](../lib/core/posix.scm) | Zero-libc Linux x86-64 / AArch64 直接 syscall 必須サブセット（`posix-error*`, `file-info*`, `directory-files`, `create-directory`, `delete-directory`, `current-directory`, `pid`, `posix-time`, `monotonic-time`, `sleep-nanoseconds` ＋ `sys-pipe`/`sys-pipe2`）([Issue #1117](issues/closed/1000-1499/1117-implement-srfi-170-posix-api-essential-subset.md)) |
| **SRFI 193** | Command line (コマンドライン情報) | **◎** | [lib/posix.scm](../lib/core/posix.scm)<br>[lib/srfi/193.sld](../lib/srfi/193.sld) | `command-line`, `command-name`, `command-args`, `script-file`, `script-directory` 完備 ([Issue #706](issues/closed/0500-0999/706-implement-r7rs-include-library-declarations-and-srfi-193-command-line.md)) |
| **SRFI 194** | Random data generators (乱数ジェネレータ) | **◎** | [lib/core/random_gen.scm](../lib/core/random_gen.scm)<br>[lib/srfi/194.sld](../lib/srfi/194.sld) | SRFI 194 全 32 エクスポート完全準拠。SRFI 27 + SRFI 158 基盤、`current-random-source`（タスクローカル `make-parameter`）・`with-random-source`・一様分布（`u1`〜`s64`・実数・直交/極座標・真偽値・文字・文字列）・非一様分布（Bernoulli, Binomial [BTRS], Categorical, Normal [Marsaglia polar], Exponential, Geometric, Poisson [Knuth/PTRS], Zipf [ZRI]）・幾何分布（sphere, ellipsoid, ball）・`gsampling` 完備 ([Issue #1175](issues/closed/1000-1499/1175-implement-srfi-194-random-data-generators.md)) |
| **SRFI 216** | SICP Prerequisites (SICP 演習前提機能) | **◎** | [lib/core/sicp.scm](../lib/core/sicp.scm)<br>[lib/srfi/216.sld](../lib/srfi/216.sld) | SRFI 216 準拠。`true` / `false` / `nil` / `the-empty-stream` / `stream-null?` / `cons-stream`（`delay` 遅延ストリーム）・`runtime`（`(scheme time)` マイクロ秒単調時間）・`random`（`(srfi 27)` 整数/実数乱数）・`parallel-execute` / `test-and-set!`（`(srfi 18)` グリーンスレッド/ミューテックス排他）・`amb`（`call/cc`＋失敗スタックによるバックトラック選択）・CWE-20 入力検証（`tests/srfi/test_srfi_216.scm` 35/35 PASS across 4 modes）([Issue #1176](issues/closed/1000-1499/1176-implement-srfi-216-sicp-prerequisites.md)) |
| **SRFI 252** | Property Testing (プロパティベーステスト) | **◎** | [lib/core/property.scm](../lib/core/property.scm)<br>[lib/srfi/252.sld](../lib/srfi/252.sld) | SRFI 252 公式全 31 エクスポート完全準拠（欠落 0・非標準混入 0）。SRFI 194 `current-random-source`（タスクローカル `make-parameter`）・SRFI 27 統合、決定論的先頭エッジケース列（59-bit signed fixnum 境界・`±inf.0`/`+nan.0`/`-0.0`・`#\null`/Unicode・空コレクション・`max-len` 32 ハードクランプ撤廃）、専用 `property-test-runner` 整形出力とコア `stdout` 分離（`test-runner-null` 完全サイレント）、`PROTEUS_LARGE_LIBS` 移設・AOT オンデマンド展開（`aot-stdlib-baked-library-name?` から `252` 除外・`64` 維持）、全 5 インタプリタモード＋AOT ELF 検証済 ([Issue #1178](issues/closed/1000-1499/1178-complete-srfi-252-full-compliance-and-srfi194-integration.md) / [Issue #1177](issues/closed/1000-1499/1177-fix-srfi-252-critical-bugs-srfi64-integration-and-import.md) / 初期実装: [Issue #821](issues/closed/0500-0999/821-implement-srfi-252-property-based-testing-library.md)) |

---

## 3. R7RS 仕様トレーサビリティとライブラリメタデータ管理規約 (Issue #561)

Proteus における R7RS 標準準拠ライブラリおよびコンパイラモジュールの開発・保守においては、**「パターンB（ライブラリ宣言でのメタデータ集約）」と「セクションコメント（`;; §X.Y.Z`）」のハイブリッド方式** を公式規約として採用する。

### 3.1 ハイブリッド方式採択の理由
1. **R7RS 構文規則への完全適合**:
   `define-library` (§5.1) 配下の節は `export`, `import`, `begin`, `include`, `cond-expand` 等に限定されており、独自拡張構文を避けてコメント形式で仕様節を明記することで、コンパイラパーサ ([Pass 010](../src/frontends/scheme/010_library.scm)) を一切阻害せず、100% の規格ポータビリティを保証する。
2. **粒度 (Granularity) の整合**:
   R7RS 仕様書の節番号（例: §5.3.3, §6.10）は機能グループ単位で定義されているため、ライブラリファイルヘッダおよび手続きセクション見出しコメントで管理することが自然であり、重複や保守コストを最小化できる。
3. **AOT ネイティブコンパイラとの親和性**:
   手続き内の docstring 式（パターンA）のような実行時メタデータ保持機構を排除し、コードサイズ・ヒープ割当・実行時オーバーヘッドを完全にゼロに保つ。

### 3.2 具体的コーディング記法

#### ① ライブラリ定義ファイル (`*.sld`)
ライブラリヘッダに R7RS 仕様番号および本ドキュメントへのトレーサビリティを明記する：
```scheme
;;; =====================================================================
;;; (scheme base) -- R7RS-small §5.1, §5.3, §6.1-§6.4
;;; Specification:
;;;   - §5.3.3: Derived expression types (let*, letrec*, cond, ...)
;;;   - §6.10:  Control features (values, call-with-values, dynamic-wind)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =====================================================================

(define-library (scheme base)
  (export cond case and or let* letrec*
          values call-with-values
          dynamic-wind)
  (import (scheme core-primitives))
  (include "base/derived-syntax.scm"
           "base/control.scm"))
```

#### ② モジュール実装ファイル (`lib/*.scm`)
各マクロ定義・手続き定義の直前にセクション番号見出しコメントを付与する：
```scheme
;; ---------------------------------------------------------------------
;; §5.3.3 Derived expression types: let*
;; ---------------------------------------------------------------------
(define-syntax let*
  (syntax-rules ()
    ((let* () body1 body2 ...)
     (let () body1 body2 ...))
    ((let* ((name val) rest ...) body1 body2 ...)
     (let ((name val))
       (let* (rest ...) body1 body2 ...)))))
```

#### ③ コンパイラ内部エラー診断 (Diagnostic Traceability)
マクロ展開器 ([Pass 020](../src/frontends/scheme/020_macro_expander.scm)) や構文脱糖器 ([Pass 030](../src/frontends/scheme/030_desugar.scm)) で構文エラーを検出した場合、エラーメッセージに仕様節タグを含める：
```scheme
(error "syntax-error [R7RS §5.3.3]: invalid formals in define-values" form)
```

---

## 4. まとめと今後のロードマップ

1. **R7RS-small コア言語としての達成度**:
   - 構文、第一級継続 (`call/cc` + `dynamic-wind`)、多値 (`values` / `call-with-values`)、完全ゼロアロケーション 2-Space GC、ベクタ、バイトベクタ、遅延評価 (`delay` / `force`)、衛生的マクロ展開器、自前 S 式パーサ/プリンタなど、スタンドアロンな Scheme ネイティブ実行系として **基盤機能の約 90% 以上を完備**。
2. **実装完了済みの主要機能 (Recently Closed Issues)**:
   - [Issue #550](issues/closed/0500-0999/550-implement-r7rs-lazy-evaluation-delay-force.md): `delay`, `force`, `delay-force`, `promise?` (遅延評価)
   - [Issue #551](issues/closed/0500-0999/551-expand-r7rs-standard-library-procedures.md): `list-copy`, `make-list`, `string-copy!`, `string-fill!` 等のシーケンス操作拡充
   - [Issue #555](issues/closed/0500-0999/555-implement-r7rs-list-accessors-list-tail-ref-set.md): `list-tail`, `list-ref`, `list-set!` (リストインデックス操作)
   - [Issue #556](issues/closed/0500-0999/556-implement-r7rs-character-comparison-predicates.md): `char<?`, `char>?`, `char<=?`, `char>=?` (文字順序比較)
   - [Issue #557](issues/closed/0500-0999/557-implement-r7rs-string-vector-list-conversions-and-string-ordering.md): `string->list`, `list->string`, `string->vector`, `vector->string`, `string<?`, `string>?`, `string<=?`, `string>=?` (文字列・ベクタ・リスト相互変換および文字列順序比較述語)
   - [Issue #558](issues/closed/0500-0999/558-implement-r7rs-elementary-integer-math-procedures.md): `square`, `gcd`, `lcm`, `expt`, `remainder` (基本整数算術)
   - [Issue #559](issues/closed/0500-0999/559-implement-r7rs-do-loop-syntax.md): `do` (反復実行構文)
   - [Issue #560](issues/closed/0500-0999/560-implement-r7rs-define-values-syntax.md): `define-values` (多値定義構文)
   - [Issue #592](issues/closed/0500-0999/592-implement-r7rs-internal-definition-desugaring.md): 内部定義（内部 define / 相互再帰）の脱糖
   - [Issue #647](issues/closed/0500-0999/647-implement-r7rs-syntax-error-syntax.md): `syntax-error` (マクロ構文エラー報告構文)
   - [Issue #648](issues/closed/0500-0999/648-implement-srfi-1-higher-order-list-procedures.md): SRFI 1 高階リスト操作手続き群 (`fold`, `filter`, `iota`, `partition`, `any`, `every` 等) の完全実装
   - [Issue #649](issues/closed/0500-0999/649-implement-r7rs-hash-table-api.md): SRFI 69 / SRFI 125 / `(scheme hash-table)` 汎用ハッシュテーブル API の完全実装
   - [Issue #657](issues/closed/0500-0999/657-implement-r7rs-let-syntax-and-letrec-syntax.md): `let-syntax` / `letrec-syntax` (局所マクロ束縛および局所相互再帰マクロ構文) の完全実装
   - [Issue #658](issues/closed/0500-0999/658-expand-r7rs-cond-expand-feature-identifiers.md): `cond-expand` R7RS 標準機能識別子群の網羅的拡充
   - [Issue #659](issues/closed/0500-0999/659-implement-r7rs-include-ci-syntax.md): `include-ci` 大小文字非区別ソース取り込み構文の完全実装
   - [Issue #660](issues/closed/0500-0999/660-implement-r7rs-bytevector-ports-and-ready-predicates.md): `open-input-bytevector`, `open-output-bytevector`, `get-output-bytevector`, `char-ready?`, `u8-ready?` の完全実装
   - [Issue #661](issues/closed/0500-0999/661-implement-r7rs-scheme-time-procedures.md): `(scheme time)` 時間計測手続き (`current-second`, `current-jiffy`, `jiffies-per-second`) の完全実装
   - [Issue #662](issues/closed/0500-0999/662-implement-srfi-141-integer-division.md): SRFI 141 整数除算全 6 モード (`floor`, `truncate`, `ceiling`, `round`, `euclidean`, `centered`) の完全実装
   - [Issue #663](issues/closed/0500-0999/663-implement-srfi-111-boxes.md): SRFI 111 / `(scheme box)` ボックス型 (`box`, `box?`, `unbox`, `set-box!`) の完全実装
   - [Issue #664](issues/closed/0500-0999/664-implement-srfi-145-assumptions.md): SRFI 145 前提表明構文 (`assume`, `assert`) の完全実装
   - [Issue #665](issues/closed/0500-0999/665-enforce-r7rs-specification-traceability-and-diagnostic-tags.md): R7RS 仕様トレーサビリティ管理規約の全ライブラリ適用および診断タグ自動検証の確立
   - [Issue #701](issues/closed/0500-0999/701-implement-srfi-128-comparators.md): SRFI 128 / `(scheme comparator)` 第一級コンパレータ・ハッシュ関数の完全実装
   - [Issue #702](issues/closed/0500-0999/702-implement-srfi-113-sets-and-bags.md): SRFI 113 / `(scheme set)` 集合 (Sets) および多重集合 (Bags) の完全実装
   - [Issue #703](issues/closed/0500-0999/703-implement-srfi-41-streams.md): SRFI 41 / `(scheme stream)` 偶数型遅延ストリームおよび内包表記の完全実装
   - [Issue #704](issues/closed/0500-0999/704-implement-srfi-158-generators-and-accumulators.md): SRFI 158 / `(scheme generator)` ジェネレータおよびアキュムレータの完全実装
   - [Issue #705](issues/closed/0500-0999/705-implement-r7rs-base-remaining-procedures-and-features.md): R7RS-small `(scheme base)` 残余手続き群 (`features`, ポートオープン述語, 複数引数 map/for-each 等) の完全実装
   - [Issue #706](issues/closed/0500-0999/706-implement-r7rs-include-library-declarations-and-srfi-193-command-line.md): R7RS-small `include` / `include-ci` ライブラリ宣言および SRFI 193 コマンドライン引数の完全実装
   - [Issue #707](issues/closed/0500-0999/707-implement-srfi-117-list-queues-and-srfi-127-lazy-sequences.md): SRFI 117 / `(scheme list-queue)` および SRFI 127 / `(scheme lseq)` の完全実装
   - [Issue #708](issues/closed/0500-0999/708-implement-srfi-14-character-sets.md): SRFI 14 / `(scheme charset)` 文字集合および集合代数演算の完全実装
   - [Issue #709](issues/closed/0500-0999/709-implement-srfi-146-immutable-mappings.md): SRFI 146 / `(scheme mapping)` 永続的イミュータブル連想マッピングの完全実装
   - [Issue #710](issues/closed/0500-0999/710-implement-srfi-116-immutable-lists-and-srfi-134-immutable-deques.md): SRFI 116 / `(scheme ilist)` および SRFI 134 / `(scheme ideque)` の完全実装
   - [Issue #711](issues/closed/0500-0999/711-implement-r7rs-exact-rationals-rounding-and-rationalize.md): R7RS-small 完全数値塔 正確有理数 `<ratnum>`、丸め関数、`rationalize` の完全実装
   - [Issue #712](issues/closed/0500-0999/712-implement-r7rs-inexact-flonums-exactness-conversions-and-ieee-predicates.md): R7RS-small 不正確浮動小数点数 `<flonum>`、正確性変換、IEEE 述語群の完全実装
   - [Issue #713](issues/closed/0500-0999/713-implement-r7rs-scheme-inexact-transcendental-math-library.md): R7RS-small `(scheme inexact)` 超越関数数学ライブラリの完全実装
   - [Issue #714](issues/closed/0500-0999/714-implement-r7rs-scheme-complex-arithmetic-library.md): R7RS-small `(scheme complex)` 複素数算術ライブラリの完全実装
   - [Issue #715](issues/closed/0500-0999/715-implement-r7rs-numeric-tower-reader-printer-and-radix-formatting.md): R7RS-small 数値塔 S 式リーダー・プリンタ・基数フォーマットの完全実装
   - [Issue #716](issues/closed/0500-0999/716-implement-r7rs-environment-specifiers-and-library-import-environments.md): R7RS-small §6.12 環境指定子およびライブラリインポート環境の完全実装
   - [Issue #717](issues/closed/0500-0999/717-implement-r7rs-scheme-eval-embedded-metacircular-evaluator.md): R7RS-small `(scheme eval)` 組み込みメタサーキュラー評価器の完全実装
   - [Issue #718](issues/closed/0500-0999/718-implement-r7rs-scheme-load-repl-and-r5rs-full-compliance.md): R7RS-small `(scheme load)`, `(scheme repl)`, `(scheme r5rs)` 完全準拠化と動的ロードの完全実装（**R7RS-small 全 16 標準ライブラリ 100% 完全準拠達成**）
   - [Issue #819](issues/closed/0500-0999/819-implement-srfi-64-test-suites-library-and-custom-test-runners.md): SRFI 64 / `(srfi 64)` ユニットテスト標準 API・テストスイート階層化・拡張テストランナーの完全実装
   - [Issue #820](issues/closed/0500-0999/820-implement-srfi-78-lightweight-testing-library.md): SRFI 78 / `(srfi 78)` 軽量テストライブラリ・アロー記法・SRFI 64 透過連携の完全実装
   - [Issue #821](issues/closed/0500-0999/821-implement-srfi-252-property-based-testing-library.md): SRFI 252 / `(srfi 252)` プロパティベーステスト・決定論的 PRNG ジェネレータ群の完全実装
   - [Issue #822](issues/closed/0500-0999/822-unify-existing-test-suites-to-srfi-64-and-update-compliance-docs.md): 既存テストスイートの SRFI 64 統一・引数順序是正および Nanopass 共通ハーネスの統合
   - [Issue #823](issues/closed/0500-0999/823-unify-test-runner-output-formats-and-add-verbose-mode.md): Proteus テストスイート表示形式の SRFI 64 統一フォーマッタ導入とログ出力整流化
   - [Issue #1023](issues/closed/1000-1499/1023-build-proteus-cng-binary-and-native-mmap-execution.md): `bin/proteus-cng` スタンドアロン AOT ビルドおよび W^X `mmap`/`mprotect` ネイティブ実行・R7RS リーダー強化
   - [Issue #1024](issues/closed/1000-1499/1024-align-proteus-cng-jit-with-aot-stdlib-and-r7rs-conformance.md): `bin/proteus-cng` ホスト `proteus_stdlib` 動的リンク・`scope-resolve-all` 整合・`'#( ... )` / 多引数比較 / タグ識別バグ修正・`bin/proteus` R7RS 整合
   - [Issue #1014](issues/closed/1000-1499/1014-implement-aot-compiled-fast-bytecode-vm-scheme-interpreter.md): AOT 化高速バイトコード VM インタプリタ（`bin/proteus-vm`, 静的バイトコード検証・Fuel 上限・末尾呼び出し最適化・3系統差分検証）実装
   - [Issue #1025](issues/closed/1000-1499/1025-unify-r7rs-frontend-with-explicit-env-for-aot-cng-ssot.md) / [Issue #1026](issues/closed/1000-1499/1026-unify-core-anf-stage-poly-evaluator-and-futamura-projections.md) / [Issue #1027](issues/closed/1000-1499/1027-migrate-eval-and-proteus-jit-to-shared-frontend-and-core-anf-ssot.md): 共通 R7RS フロントエンド SSOT（`r7rs-frontend-compile-to-core-anf`）・Core ANF ステージ多相評価器 SSOT（`eval-core-anf`）・`bin/proteus` からの `mini-eval` 完全廃止と SSOT 統合（`bin/proteus` **`697/923` = `75.5%`** 達成）
   - [Issue #1028](issues/closed/1000-1499/1028-unify-proteus-jit-and-cng-with-toggleable-jit-option.md): `bin/proteus` ⇄ `bin/proteus-cng` 単一バイナリ統合（`bin/proteus-cng -> proteus`）および `--jit` / `--no-jit` / `--mode=cng|trace|eval` 着脱 CLI 実装（R7RS 923 件：`proteus` **`697/923` (`9.69 s`)** / `proteus --no-jit` **`697/923` (`9.72 s`, 923/923 完全一致)** / `proteus-cng` **`610/923` (`21.81 s`)**）
   - [Issue #1034](issues/closed/1000-1499/1034-export-r7rs-stdlib-bindings-and-optional-args-to-eval-core-anf.md): R7RS Phase R1 — `lib/eval.scm` の動的環境バインディング一括補完・境界チェック付きオプショナル引数ラッパー・`%eval-equal?`（バイトベクタ比較統合）により、`bin/proteus` / `--no-jit` **`804/923` (`87.1%`)**・`bin/proteus-vm` **`797/923` (`86.3%`)**・`bin/proteus-cng` **`634/923` (`68.7%`)** へ大幅向上（`6.8 Vectors` **43/43**、`6.9 Bytevectors` **39/39**、`6.10 Control Features` **30/30** 達成）
   - [Issue #1035](issues/closed/1000-1499/1035-enhance-r7rs-reader-datum-labels-and-unicode-char-string-folding.md): R7RS Phase R2 — `lib/reader.scm`（`#true`/`#false` 境界・datum ラベル `#0=(1 . #0#)`・`#u8(...)` 実バイトベクタ構築・`#\x` / `#!fold-case` / 文字列行継続）および `lib/char.scm` / `lib/string.scm`（Unicode 文字カテゴリ＆UTF-8 特殊ケース折りたたみ）強化により、`bin/proteus` / `--no-jit` **`848/923` (`91.9%`)**・`bin/proteus-vm` **`847/923` (`91.8%`)**・`bin/proteus-cng` **`666/923` (`72.2%`)** へ到達（`6.7 Strings` **130/130**・`Read syntax` **68/69**・`6.6 Characters` **78〜79/79**）
   - [Issue #1032](issues/closed/1000-1499/1032-raise-proteus-cng-r7rs-conformance-via-stdlib-macros-and-ssot-fallback.md): `bin/proteus-cng` R7RS 適合率向上 — `%cng-normalize-literals`（`#u8(...)` ネイティブ正規化）、ネイティブモード `define`/`set!`/`define-syntax` 環境維持、`*cng-r7rs-core-prelude*`（`equal?` → `%eval-equal?`, `write-string` 3/4 引数, `read-string`, `read-bytevector`）拡充、およびコンパイル時未対応構文の 1 回限り非再帰 SSOT（`make-interaction-environment` / `eval`）透過フォールバックにより、**`bin/proteus-cng` を `666/923 (72.2%)` → `832/923 (90.1%)`（+166 PASS：`6.9 Bytevectors` 37/39、`6.10 Control Features` 30/30、`6.13 I/O` 53/59）** へ引き上げつつ、性能退行ゼロ（`startup`: `7.37 ms` / `fib_30`: `12.76 ms` / `loop_1m`: `9.56 ms`）を達成
   - [Issue #1036](issues/closed/1000-1499/1036-enable-dynamic-let-syntax-letrec-syntax-and-define-record-type.md): R7RS Phase R3 — `lib/eval.scm` への衛生的 `let-syntax`/`letrec-syntax`・完全 R7RS `syntax-rules`（カスタム省略記号・`_` リテラル・省略記号後方パターン・エスケープ省略記号・%eval-body ローカル内部定義フレーム）＆ CWE-674 展開深度リミット＆CWE-843 非重複 RTD 動的 `define-record-type` 実装、`compiler/eval_in_language.scm` / `driver/jit.scm` / `vm/bytecode_compiler.scm` / `driver/vm_main.scm` 接続、および `run_r7rs_jit_cng.py` 定義スキップ解除により、**`4.3 Macros` 17/17 (100%)・`5 Program structure` 15/15 (100%)** を達成し、`bin/proteus` / `--no-jit` **`870/923` (`94.3%`)**・`bin/proteus-vm` **`880/923` (`95.3%`)**・`bin/proteus-cng` **`842/923` (`91.2%`)** へ到達
   - [Issue #1037](issues/closed/1000-1499/1037-fix-r7rs-number-tower-exceptions-promises-and-cyclic-list-edge-cases.md): R7RS Phase R4 — 数値塔述語・精度保持（`%real?` / `%rational?` / `%integer?`・巨大有限浮動小数点 `1.7976931348623157e308` / 先頭 `.3`・`exact-integer-sqrt` / `expt` / `remainder` / `gcd` / `lcm` / `max` / `min` inexact 伝播・複素数 `sqrt`・2引数 `log`）、R7RS 例外ハンドラ＆型述語（`with-exception-handler` / `raise` 二次例外 / `raise-continuable` / nested `guard` 再送出 / `file-error?` / `read-error?`）、`delay`/`delay-force`/`force`/`%%make-promise`、`list?` Floyd 循環検出（CWE-835）、および `current-second` inexact 返却の統合修正により、**`6.4 Lists` 51/51 (100%)・`6.14 System` 11/11 (100%)・`6.2 Numbers` 201/208・`6.11 Exceptions` 18/20・`4.2 Derived` 62/63** を達成し、`bin/proteus` / `--no-jit` **`909/923` (`98.5%`)**・`bin/proteus-vm` **`908/923` (`98.4%`)**・`bin/proteus-cng` **`869/923` (`94.1%`)**（`TIMEOUT 0`）へ到達
   - [Issue #1121](issues/closed/1000-1499/1121-eliminate-interpreter-eval-fallbacks-and-optimize-ascii-strings.md): DSN-38 Step 2-3 — `*cng-ssot-fallback-syms*`・`%ssot-uses-dynamic-macro-or-record?`・`%tiered-uses-dynamic-macro?`・`%vm-uses-dynamic-macro?` から `define-record-type`/`guard`/`with-exception-handler`/`raise`/`case-lambda`/文字列操作を削減し、`*utf8-ascii-cache*` 8 スロット ASCII `O(1)` 高速パス＆`(with-fuel-limit n thunk)` リクエスト燃料隔離を実装して全 4 エンジン **`923/923 (100%)`** (`bin/proteus`: 3.20s / `bin/proteus-cng`: 7.04s / `--no-jit`: 3.61s / `bin/proteus-vm`: 2.61s) を維持・達成
3. **アーキテクチャ特性に基づく設計の進化**:
   - `eval`, `load`, `repl` などの動的実行系は、メタサーキュラー評価器および `open-input-file` / `port-read` 動的ロード機構により、Issue #716-#718 にて **R7RS-small 全 16 標準ライブラリの 100% 完全準拠 (◎)** を達成。
   - 数値塔（Number Tower）は、62-bit 即値 Fixnum、ヒープ有理数 (`<ratnum>`)、倍精度浮動小数点数 (`<flonum>`)、および直交・極形式複素数 (`<compnum>`) を完備し、Issue #711-#715 にて完全準拠を達成。
4. **3 系統動的インタプリタ（`bin/proteus` / `bin/proteus-cng` / `bin/proteus-vm`）`ilisp/tests/r7rs_tests.scm` 923 件実測比較（#1023 → #1024 → #1014）**:
   - 実行コマンド: `make test_r7rs_vm_cng`（全 1,188 トップレベル形式、923 `test`/`test-assert` ケース）。

| エンジン | マイルストーン | PASS | FAIL | ERROR | TIMEOUT | TOTAL | 準拠率 | 実行時間 | 主な位置づけ・改善内容 |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| `bin/proteus` | `#1023` (ベースライン) | `168` | `747` | `0` | `8` | `923` | `18.2%` | `4.86 s` | `mini-eval` の `(else 0)` による偽陽性含む |
| `bin/proteus` | `#1024` | `566` | `210` | `136` | `11` | `923` | `61.3%` | `9.22 s` | サイレント `0` 撤廃・ホットループ JIT 維持＋`lib/eval.scm` (`letrec` 修正) 接続（+398 PASS） |
| **`bin/proteus`** | **`#1027` (最新)** | **`697`** | **`78`** | **`135`** | **`13`** | **`923`** | **`75.5%`** | `17.53 s` | `mini-eval` 完全廃止・共通フロントエンド (`#1025`)＋`eval-core-anf` SSOT (`#1026`)＋メタトレーシング JIT 統合（**+131 PASS vs `#1024`、3系統中最高準拠率**） |
| `bin/proteus-cng` | `#1023` (ベースライン) | `232` | `11` | `556` | `124` | `923` | `25.1%` | `103.35 s` | 未リンク `call 0x0` による `SIGSEGV` ループタイムアウト 124 件・`stdlib` 未解決 540 件 |
| `bin/proteus-cng` | **`#1027` (最新)** | **`610`** | **`102`** | **`202`** | **`9`** | **`923`** | **`66.1%`** | `30.60 s` | `proteus_host_export_table` 接続・共通フロントエンド (`#1025`)＋SSOT `eval` バックエンド接続（**+378 PASS vs `#1023`**） |
| **`bin/proteus-vm`** | **`#1014`** | **`695`** | **`77`** | **`147`** | **`4`** | **`923`** | **`75.3%`** | **`3.96 s`** | AOT 化高速バイトコード VM（静的検証・Fuel 上限・O(1) TCO・`define-record-type`/`syntax-rules` 対応）。最速完了 (`3.96 s`) |

   - **3 系統差分一致率 (`#1027` 実測)**:
     - `proteus` vs `proteus-cng` (`#1027`): 両方 PASS = **`575`**（`#1024` 比 **+120**）、`proteus-cng` のみ PASS = `35`、`proteus` のみ PASS = `122`。
     - 3 系統統合（`#1014` 基準 `proteus-vm` 込み）: 全 3 系統 PASS = `452`、`proteus-vm` + `proteus-cng` 両方 PASS = `570`、`proteus-vm` のみ単独 PASS = `24`。
   - **セクション別 PASS 内訳 (`#1027` `proteus` / `proteus-cng` ＆ `#1014` `proteus-vm`: PASS / TOTAL)**:

| セクション | **`bin/proteus` (#1027)** | `bin/proteus-cng` (#1027) | `bin/proteus-vm` (#1014) | セクション | **`bin/proteus` (#1027)** | `bin/proteus-cng` (#1027) | `bin/proteus-vm` (#1014) |
| :--- | :---: | :---: | :---: | :--- | :---: | :---: | :---: |
| **4.1 Primitive expression types** | **25/25** | 23/25 | 25/25 | **6.6 Characters** | **71/79** | 55/79 | 71/79 |
| **4.2 Derived expression types** | **55/63** | 38/63 | 49/63 | **6.7 Strings** | **86/130** | 89/130 | 86/130 |
| **4.3 Macros** | 0/17 | 0/17 | 0/17 | **6.8 Vectors** | 10/43 | **24/43** | 10/43 |
| **5 Program structure** | **10/15** | 6/15 | 10/15 | **6.9 Bytevectors** | 13/39 | 13/39 | **14/39** |
| **6.1 Equivalence Predicates** | **25/25** | 22/25 | 25/25 | **6.10 Control Features** | **25/30** | 11/30 | 25/30 |
| **6.2 Numbers** | **188/208** | 145/208 | 184/208 | **6.11 Exceptions** | 12/20 | 7/20 | **13/20** |
| **6.3 Booleans** | **18/18** | 18/18 | 18/18 | **6.12 Environments & eval** | 3/4 | 3/4 | **4/4** |
| **6.4 Lists** | **47/51** | 47/51 | 47/51 | **6.13 Input and output** | 34/59 | 34/59 | **39/59** |
| **6.5 Symbols** | **17/17** | 17/17 | 17/17 | **Read syntax / 6.14 System** | **49/69 / 9/11** | 49/69 / 9/11 | 49/69 / 9/11 |

   - **`bin/proteus-cng` 残余非 PASS 内訳**: `ERROR 206`（`[LIR COMPILER ERROR] Unbound Variable` 195 件 — 主にハーネスがスキップする `define-syntax`/`define-record-type` 由来局所束縛・`guard`/`define-values`/`parameterize` 等、その他 `type-error` 3、`Arity Mismatch` 2、`apply-syntax-rules-macro` 2、`sqrt`/`member`/`assoc`/`read EOF` 各 1）、`FAIL 100`、`TIMEOUT 9`。
   - **AOT (`proteus-modular` + `stdlib_macros.scm` + `proteus_stdlib.o`) パリティ検証**: 主要 5 項目（ネスト `let` シャドウイング=`35`, `(real? +inf.0)`=`#t`, `(vector? '#(1 2 3))`=`#t`, `(< 1 2 3)`=`#t`, `(bytevector? '())`=`#f`）で **5/5 (100%) 一致**。
5. **R7RS Phase R1（Issue #1034）923 件実測比較（`#1028/#1030` → `#1034`）**:
   - 実行コマンド: `python3 proteus/tests/run_r7rs_jit_cng.py --include-no-jit --include-vm`

| エンジン | PASS | FAIL | ERROR | TIMEOUT | TOTAL | 準拠率 | 実行時間 | 差分サマリー |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| **`bin/proteus`** | **`804`** | `79` | `27` | `13` | `923` | **`87.1%`** | `9.68 s` | `#1028` (`697`) 比 **+107 PASS** (`6.8 Vectors` 43/43, `6.9 Bytevectors` 39/39, `6.10 Control` 30/30) |
| **`proteus --no-jit`** | **`804`** | `79` | `27` | `13` | `923` | **`87.1%`** | `9.79 s` | `bin/proteus` と **923/923 ステータス完全一致** |
| **`bin/proteus-vm`** | **`797`** | `77` | `45` | `4` | `923` | **`86.3%`** | **`3.92 s`** | `#1030` (`695`) 比 **+102 PASS** (`6.8 Vectors` 43/43, `6.9 Bytevectors` 38/39, `6.13 I/O` 53/59) |
| **`bin/proteus-cng`** | **`634`** | `105` | `175` | `9` | `923` | **`68.7%`** | `14.94 s` | `#1029` (`610`) 比 **+24 PASS** (`6.8 Vectors` 41/43) |
6. **R7RS Phase R2（Issue #1035）923 件実測比較（`#1034` → `#1035`）**:
   - 実行コマンド: `python3 proteus/tests/run_r7rs_jit_cng.py --include-no-jit --include-vm`

| エンジン | PASS | FAIL | ERROR | TIMEOUT | TOTAL | 準拠率 | 実行時間 | 差分サマリー |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| **`bin/proteus`** | **`848`** | `36` | `26` | `13` | `923` | **`91.9%`** | `9.70 s` | `#1034` (`804`) 比 **+44 PASS** (`6.7 Strings` **130/130**, `Read syntax` **68/69**, `6.6 Characters` **78/79**) |
| **`proteus --no-jit`** | **`848`** | `36` | `26` | `13` | `923` | **`91.9%`** | `9.74 s` | `bin/proteus` と **923/923 ステータス完全一致** |
| **`bin/proteus-vm`** | **`847`** | `33` | `39` | `4` | `923` | **`91.8%`** | **`3.97 s`** | `#1034` (`797`) 比 **+50 PASS** (`6.6 Characters` **79/79**, `6.7 Strings` **130/130**, `Read syntax` **68/69**) |
| **`bin/proteus-cng`** | **`666`** | `36` | `212` | `9` | `923` | **`72.2%`** | `15.01 s` | `#1034` (`634`) 比 **+32 PASS** (`6.7 Strings` 114/130, `Read syntax` 66/69) |
7. **CNG R7RS 適合率 90% 超達成（Issue #1032）923 件実測比較（`#1035` → `#1032`）**:
   - 実行コマンド: `python3 proteus/tests/run_r7rs_jit_cng.py --include-no-jit --include-vm`

| エンジン | PASS | FAIL | ERROR | TIMEOUT | TOTAL | 準拠率 | 実行時間 | 差分サマリー |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| **`bin/proteus`** | **`848`** | `36` | `26` | `13` | `923` | **`91.9%`** | `9.57 s` | `#1035` (`848`) 退行ゼロ |
| **`proteus --no-jit`** | **`848`** | `36` | `26` | `13` | `923` | **`91.9%`** | `9.67 s` | `bin/proteus` と **923/923 ステータス完全一致** |
| **`bin/proteus-vm`** | **`847`** | `33` | `39` | `4` | `923` | **`91.8%`** | **`3.93 s`** | `#1035` (`847`) 退行ゼロ |
| **`bin/proteus-cng`** | **`832`** | `43` | `36` | `12` | `923` | **`90.1%`** | `16.56 s` | `#1035` (`666`) 比 **+166 PASS** (`4.1` 25/25, `6.9` **37/39**, `6.10` **30/30**, `6.13` **53/59**) |
8. **R7RS Phase R3（Issue #1036）923 件実測比較（`#1032` → `#1036`）**:
   - 実行コマンド: `python3 proteus/tests/run_r7rs_jit_cng.py --include-no-jit --include-vm`

| エンジン | PASS | FAIL | ERROR | TIMEOUT | TOTAL | 準拠率 | 実行時間 | 差分サマリー |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| **`bin/proteus`** | **`870`** | `35` | `11` | `7` | `923` | **`94.3%`** | `7.63 s` | `#1032` (`848`) 比 **+22 PASS** (`4.3 Macros` **17/17**, `5 Program structure` **15/15**) |
| **`proteus --no-jit`** | **`870`** | `35` | `11` | `7` | `923` | **`94.3%`** | `7.84 s` | `bin/proteus` と **923/923 ステータス完全一致** |
| **`bin/proteus-vm`** | **`880`** | `33` | `6` | `4` | `923` | **`95.3%`** | **`4.00 s`** | `#1032` (`847`) 比 **+33 PASS** (`4.2 Derived` **61/63**, `4.3 Macros` **17/17**, `5` **15/15**) |
| **`bin/proteus-cng`** | **`842`** | `47` | `23` | `11` | `923` | **`91.2%`** | `16.98 s` | `#1032` (`832`) 比 **+10 PASS** (`4.3 Macros` **5/17**, `5 Program structure` **15/15**) |
9. **R7RS Phase R4（Issue #1037）923 件実測比較（`#1036` → `#1037`）**:
   - 実行コマンド: `python3 proteus/tests/run_r7rs_jit_cng.py --include-no-jit --include-vm`

| エンジン | PASS | FAIL | ERROR | TIMEOUT | TOTAL | 準拠率 | 実行時間 | 差分サマリー |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| **`bin/proteus`** | **`909`** | `13` | `1` | `0` | `923` | **`98.5%`** | `3.35 s` | `#1036` (`870`) 比 **+39 PASS** (`4.2` **62/63**, `6.2` **201/208**, `6.4` **51/51**, `6.11` **18/20**, `6.14` **11/11**, `TIMEOUT 0`) |
| **`proteus --no-jit`** | **`909`** | `13` | `1` | `0` | `923` | **`98.5%`** | `3.51 s` | `bin/proteus` と **923/923 ステータス完全一致** |
| **`bin/proteus-vm`** | **`908`** | `12` | `3` | `0` | `923` | **`98.4%`** | **`2.61 s`** | `#1036` (`880`) 比 **+28 PASS** (`6.2` **201/208**, `6.4` **51/51**, `6.11` **18/20**, `6.14` **11/11**, `TIMEOUT 0`) |
| **`bin/proteus-cng`** | **`869`** | `28` | `20` | `6` | `923` | **`94.1%`** | `13.71 s` | `#1036` (`842`) 比 **+27 PASS** (`6.2` **194/208**, `6.4` **51/51**, `6.11` **15/20**, `6.14` **11/11**) |
10. **R7RS 完全準拠 ＆ Pure-AOT 達成（[Issue #1063](issues/closed/1000-1499/1063-improve-proteus-jit-interpreter-r7rs-conformance.md) → [Issue #1064](issues/closed/1000-1499/1064-improve-proteus-aot-compiler-r7rs-conformance.md)）923 件実測比較**:
   - 実行コマンド: `make test_r7rs_jit_cng test_r7rs_aot`（[run_r7rs_jit_cng.scm](../tests/r7rs/run_r7rs_jit_cng.scm) `--include-vm --include-no-jit --strict` および `--only-pure-aot --strict`）
   - `--pure-aot` は [eval.scm](../lib/core/eval.scm) の SSOT インタプリタフォールバック（`*cng-ssot-fallback-hook*`）を完全に無効化し、x86-64 W^X ネイティブ AOT スラブ実行のみで全 923 件（19 セクション）を検証。

| エンジン | ベースライン (Issue #1064 開始時) | 最終 PASS | FAIL | ERROR | TIMEOUT | TOTAL | 準拠率 | 実行時間 | 差分サマリー |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| **`bin/proteus`** | `909` | **`923`** | `0` | `0` | `0` | `923` | **`100.0%`** | `3.80 s` | 全 19 セクション完全準拠（[Issue #1063](issues/closed/1000-1499/1063-improve-proteus-jit-interpreter-r7rs-conformance.md)） |
| **`proteus --no-jit`** | `909` | **`923`** | `0` | `0` | `0` | `923` | **`100.0%`** | `3.78 s` | `bin/proteus` と **923/923 ステータス完全一致** |
| **`bin/proteus-cng`** | `869` | **`923`** | `0` | `0` | `0` | `923` | **`100.0%`** | `6.64 s` | 全 19 セクション完全準拠（JIT との差分 0） |
| **`bin/proteus-vm`** | `908` | **`923`** | `0` | `0` | `0` | `923` | **`100.0%`** | **`2.68 s`** | 全 19 セクション完全準拠（3 モード差分 0） |
| **`bin/proteus-cng --pure-aot`** | `765` (`82.9%`) | **`923`** | `0` | `0` | `0` | `923` | **`100.0%`** | `7.65 s` | SSOT フォールバック完全遮断で +158 PASS（[test_r7rs_aot_regressions.scm](../tests/r7rs/test_r7rs_aot_regressions.scm) PASS） |

---

## 5. 原典・仕様規格参照情報源 (Primary Sources & Official Specifications)

本リファレンスおよび Proteus の Scheme 言語準拠実装における公式一次情報源（Primary Sources）は以下の通りである。

### 5.1 R7RS-small 公式規格・リファレンス
- **R7RS-small 公式ポータル**: [Scheme Reports Official Website](https://www.scheme-reports.org/)
- **R7RS-small 正典仕様書 (PDF / Errata 適用版)**: [Revised^7 Report on the Algorithmic Language Scheme - Small Language (PDF)](https://github.com/johnwcowan/r7rs-spec/blob/errata/spec/r7rs.pdf)
- **R7RS-small LaTeX ソースリポジトリ**: [GitHub: johnwcowan/r7rs-spec](https://github.com/johnwcowan/r7rs-spec)
- **R7RS-small 策定作業・投票アーカイブ**: [R7RS-small Working Documents Archive](https://small.r7rs.org/)
- **R7RS-small 標準全 335 識別子アルファベット順索引**: [GitHub: johnwcowan/r7rs-work - SmallLanguageIdentifiers.md](https://github.com/johnwcowan/r7rs-work/blob/master/SmallLanguageIdentifiers.md)
- **R7RS-small エラッタ集**: [GitHub: johnwcowan/r7rs-work - R7RSSmallErrata.md](https://github.com/johnwcowan/r7rs-work/blob/master/R7RSSmallErrata.md)

### 5.2 R7RS-large (Working Group 2) 公式エディション・ドケット
- **R7RS ホームページ (WG2 作業リポジトリ)**: [GitHub: johnwcowan/r7rs-work - R7RSHomePage.md](https://github.com/johnwcowan/r7rs-work/blob/master/R7RSHomePage.md)
- **R7RS-large Red Edition 正典仕様 (2016)**: [GitHub: johnwcowan/r7rs-work - RedEdition.md](https://github.com/johnwcowan/r7rs-work/blob/master/RedEdition.md)
- **R7RS-large Tangerine Edition 正典仕様 (2019)**: [GitHub: johnwcowan/r7rs-work - TangerineEdition.md](https://github.com/johnwcowan/r7rs-work/blob/master/TangerineEdition.md)
- **R7RS-large カラー別ドケット一覧 (Color Dockets)**: [GitHub: johnwcowan/r7rs-work - ColorDockets.md](https://github.com/johnwcowan/r7rs-work/blob/master/ColorDockets.md)
- **R7RS-large 全ドケット索引 (WG2 Dockets)**: [GitHub: johnwcowan/r7rs-work - WG2Dockets.md](https://github.com/johnwcowan/r7rs-work/blob/master/WG2Dockets.md)
- **Yellow Docket (マクロ・構文審議仕様)**: [GitHub: johnwcowan/r7rs-work - YellowDocket.md](https://github.com/johnwcowan/r7rs-work/blob/master/YellowDocket.md)

### 5.3 SRFI (Scheme Requests for Implementation) 公式原典
- **SRFI 公式ディレクトリ・インデックス**: [Scheme Requests for Implementation (SRFI Home)](https://srfi.schemers.org/)
- **SRFI 1 (Lists)**: [SRFI 1: List Library](https://srfi.schemers.org/srfi-1/srfi-1.html)
- **SRFI 8 (RECEIVE)**: [SRFI 8: Binding to multiple values](https://srfi.schemers.org/srfi-8/srfi-8.html)
- **SRFI 9 (Record Types)**: [SRFI 9: Defining Record Types](https://srfi.schemers.org/srfi-9/srfi-9.html)
- **SRFI 11 (Multiple Values)**: [SRFI 11: Syntax for receiving multiple values](https://srfi.schemers.org/srfi-11/srfi-11.html)
- **SRFI 14 (Character Sets)**: [SRFI 14: Character-set Library](https://srfi.schemers.org/srfi-14/srfi-14.html)
- **SRFI 16 (Case-lambda)**: [SRFI 16: Syntax for procedures of variable arity](https://srfi.schemers.org/srfi-16/srfi-16.html)
- **SRFI 26 (Cut / Cute)**: [SRFI 26: Notation for Specializing Parameters without Currying](https://srfi.schemers.org/srfi-26/srfi-26.html)
- **SRFI 28 (Basic Format)**: [SRFI 28: Basic Format Strings](https://srfi.schemers.org/srfi-28/srfi-28.html)
- **SRFI 31 (REC)**: [SRFI 31: A special form rec for recursive evaluation](https://srfi.schemers.org/srfi-31/srfi-31.html)
- **SRFI 38 (Shared Structures)**: [SRFI 38: External Representation for Data With Shared Structure](https://srfi.schemers.org/srfi-38/srfi-38.html)
- **SRFI 39 (Parameters)**: [SRFI 39: Parameter objects](https://srfi.schemers.org/srfi-39/srfi-39.html)
- **SRFI 41 (Streams)**: [SRFI 41: Streams](https://srfi.schemers.org/srfi-41/srfi-41.html)
- **SRFI 45 (Iterative Lazy Algorithms)**: [SRFI 45: Primitives for Expressing Iterative Lazy Algorithms](https://srfi.schemers.org/srfi-45/srfi-45.html)
- **SRFI 60 (Integers as Bits)**: [SRFI 60: Integers as Bits](https://srfi.schemers.org/srfi-60/srfi-60.html)
- **SRFI 61 (General cond clause)**: [SRFI 61: A more general cond clause](https://srfi.schemers.org/srfi-61/srfi-61.html)
- **SRFI 64 (Test Suites)**: [SRFI 64: A Scheme API for Test Suites](https://srfi.schemers.org/srfi-64/srfi-64.html)
- **SRFI 78 (Lightweight Testing)**: [SRFI 78: Lightweight testing](https://srfi.schemers.org/srfi-78/srfi-78.html)
- **SRFI 69 (Basic Hash Tables)**: [SRFI 69: Basic Hash Tables](https://srfi.schemers.org/srfi-69/srfi-69.html)
- **SRFI 95 (Sorting & Merging)**: [SRFI 95: Sorting and Merging](https://srfi.schemers.org/srfi-95/srfi-95.html)
- **SRFI 101 (Random Access Lists)**: [SRFI 101: Purely Functional Random-Access Pairs and Lists](https://srfi.schemers.org/srfi-101/srfi-101.html)
- **SRFI 111 (Boxes)**: [SRFI 111: Boxes](https://srfi.schemers.org/srfi-111/srfi-111.html)
- **SRFI 113 (Sets and Bags)**: [SRFI 113: Sets and bags](https://srfi.schemers.org/srfi-113/srfi-113.html)
- **SRFI 115 (Regex)**: [SRFI 115: Scheme Regular Expressions](https://srfi.schemers.org/srfi-115/srfi-115.html)
- **SRFI 116 (Immutable Lists)**: [SRFI 116: Immutable Pairs and Lists](https://srfi.schemers.org/srfi-116/srfi-116.html)
- **SRFI 117 (List Queues)**: [SRFI 117: Queues based on lists](https://srfi.schemers.org/srfi-117/srfi-117.html)
- **SRFI 121 (Generators)**: [SRFI 121: Generators](https://srfi.schemers.org/srfi-121/srfi-121.html)
- **SRFI 124 (Ephemerons)**: [SRFI 124: Ephemerons](https://srfi.schemers.org/srfi-124/srfi-124.html)
- **SRFI 125 (Intermediate Hash Tables)**: [SRFI 125: Intermediate hash tables](https://srfi.schemers.org/srfi-125/srfi-125.html)
- **SRFI 127 (Lazy Sequences)**: [SRFI 127: Lazy Sequences](https://srfi.schemers.org/srfi-127/srfi-127.html)
- **SRFI 128 (Comparators)**: [SRFI 128: Comparators (reduced)](https://srfi.schemers.org/srfi-128/srfi-128.html)
- **SRFI 132 (Sort Libraries)**: [SRFI 132: Sort Libraries](https://srfi.schemers.org/srfi-132/srfi-132.html)
- **SRFI 133 (Vector Library)**: [SRFI 133: Vector Library (R7RS-compatible)](https://srfi.schemers.org/srfi-133/srfi-133.html)
- **SRFI 134 biological (Immutable Deques)**: [SRFI 134: Immutable Deques](https://srfi.schemers.org/srfi-134/srfi-134.html)
- **SRFI 135 (Immutable Texts)**: [SRFI 135: Immutable Texts](https://srfi.schemers.org/srfi-135/srfi-135.html)
- **SRFI 138 (Compiling Scheme)**: [SRFI 138: Compiling Scheme Programs](https://srfi.schemers.org/srfi-138/srfi-138.html)
- **SRFI 141 (Integer Division)**: [SRFI 141: Integer division](https://srfi.schemers.org/srfi-141/srfi-141.html)
- **SRFI 143 (Fixnums)**: [SRFI 143: Fixnums](https://srfi.schemers.org/srfi-143/srfi-143.html)
- **SRFI 144 (Flonums)**: [SRFI 144: Flonums](https://srfi.schemers.org/srfi-144/srfi-144.html)
- **SRFI 145 (Assumptions)**: [SRFI 145: Assumptions](https://srfi.schemers.org/srfi-145/srfi-145.html)
- **SRFI 146 (Mappings)**: [SRFI 146: Mappings](https://srfi.schemers.org/srfi-146/srfi-146.html)
- **SRFI 151 (Bitwise Operations)**: [SRFI 151: Bitwise Operations](https://srfi.schemers.org/srfi-151/srfi-151.html)
- **SRFI 158 (Generators and Accumulators)**: [SRFI 158: Generators and Accumulators](https://srfi.schemers.org/srfi-158/srfi-158.html)
- **SRFI 159 (Combinator Formatting)**: [SRFI 159: Combinator Formatting](https://srfi.schemers.org/srfi-159/srfi-159.html)
- **SRFI 160 (Homogeneous Numeric Vectors)**: [SRFI 160: Homogeneous numeric vectors](https://srfi.schemers.org/srfi-160/srfi-160.html)
- **SRFI 175 (ASCII Character Library)**: [SRFI 175: ASCII character library](https://srfi.schemers.org/srfi-175/srfi-175.html)
- **SRFI 178 (Bitvectors)**: [SRFI 178: Bitvector library](https://srfi.schemers.org/srfi-178/srfi-178.html)
- **SRFI 179 (Intervals & Arrays)**: [SRFI 179: Nonempty Intervals and Arrays](https://srfi.schemers.org/srfi-179/srfi-179.html)
- **SRFI 180 (JSON)**: [SRFI 180: JSON](https://srfi.schemers.org/srfi-180/srfi-180.html)
- **SRFI 189 (Maybe and Either)**: [SRFI 189: Maybe and Either: optional values and error containers](https://srfi.schemers.org/srfi-189/srfi-189.html)
- **SRFI 194 (Random data generators)**: [SRFI 194: Random data generators](https://srfi.schemers.org/srfi-194/srfi-194.html)
- **SRFI 210 (Multiple Values Procedures & Syntax)**: [SRFI 210: Procedures and Syntax for Multiple Values](https://srfi.schemers.org/srfi-210/srfi-210.html)
- **SRFI 219 (Define higher-order lambda)**: [SRFI 219: Define higher-order lambda](https://srfi.schemers.org/srfi-219/srfi-219.html)
- **SRFI 252 (Property Testing)**: [SRFI 252: Property Testing](https://srfi.schemers.org/srfi-252/srfi-252.html)

### 5.4 Scheme コミュニティ規格・実装リファレンス
- **Scheme.org Standards Index**: [Scheme.org: Standards](https://standards.scheme.org/)
- **Gauche ユーザリファレンス (R7RS / R7RS-large モジュール一覧)**: [Gauche Users Reference: R7RS large](https://practical-scheme.net/gauche/man/gauche-refj/R7RS-large.html)
- **Sagittarius Scheme R7RS-large 実装マニュアル**: [Sagittarius Users' Reference: (scheme ...) libraries](https://ktakashi.github.io/sagittarius-online-ref/section6.html)
