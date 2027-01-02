---
ID: 1461
種別: Feature
優先度: High
ステータス: Closed
完了日: 2027-01-02
---

# [FEAT/ENH] Python 3.12 フロントエンド受け入れ基盤整備（Token-Stream PEG・PEP 701/インデント字句解析器・L_py_ast・LEGB スコープ基盤） (ID: 1461)

## 1. 概要 / Summary
本 Issue は、CPython 3.12 の C11 ソースコードを `proteus-cc` でコンパイルするケーススタディ（[CS-03](../../../case_studies/CS-03-cpython_312_c11_compilation.md)）とは独立に、**Proteus のフロントエンドで Python 3.12（`.py` ソースコード）を第一級入力言語として直接パース・検証・降格できるようになるための受け入れ基盤（Phase Py0）** を整備する。

既存の Scheme（`src/frontends/scheme/`）および C99/C11（`src/frontends/c99/`）と並列に `src/frontends/python/` サブシステムを新設し、以下の 4 本柱を既存バイナリ（`proteus-boot` / `proteus-cc` / ブラウザ Wasm バジェット）への影響ゼロ（`+0 B` / `0 diff`）で構築する。

1. **Token-Stream Packrat PEG ランタイム**（[`src/peg/token_runtime.scm`](../../../../src/peg/token_runtime.scm)）: 文字ストリーム専用の現行 [`runtime.scm`](../../../../src/peg/runtime.scm) と並列で、`<peg-token>` ベクタを入力とする二重 CPS + Warth 直接／間接左再帰 + Soft Keyword + Cut 演算子対応の PEG エンジンを提供する。
2. **Python 3.12 準拠トークナイザ**（[`src/frontends/python/tokenizer.scm`](../../../../src/frontends/python/tokenizer.scm)）: オフサイドルール（`INDENT`/`DEDENT`/`NEWLINE`/`NL`/`COMMENT`）、暗黙／明示行継続、全 35 予約語・4 ソフトキーワード（`match`/`case`/`_`/`type`）、数値リテラル（`_`・`0x`/`0o`/`0b`・先頭ゼロ拒否）、文字列/バイト列、および **PEP 701 f-string 状態機械** を実装し、CPython 3.12 の `tokenize.generate_tokens` と差分検証する。
3. **Python 3.12 正規 AST IR (`L_py_ast`) と構造検証器**（[`src/frontends/python/py_lang.scm`](../../../../src/frontends/python/py_lang.scm)）: CPython 3.12 `Python.asdl`（PEP 634 `match`/`case`、PEP 654 `except*`、PEP 695 `type` 文・型パラメータ、PEP 701 `JoinedStr`/`FormattedValue`）をカバーする全 77 コンストラクタ群と深さ上限付き `verify-py-ast` を提供する。
4. **LEGB / PEP 709 / PEP 695 スコープ解析器 ＆ 垂直スライス検証**（[`src/frontends/python/scope_legb.scm`](../../../../src/frontends/python/scope_legb.scm) / [`src/frontends/python/frontend_prep.scm`](../../../../src/frontends/python/frontend_prep.scm)）: [`src/core/binding.scm`](../../../../src/core/binding.scm) を再利用して `local`/`param`/`global-explicit`/`global-implicit`/`nonlocal`/`cell`/`free`/`type-param` を確定し、クラススコープのスキップ、PEP 709 内包表記インライン化、PEP 572 `:=`（ウォルラス演算子）衝突検出、および垂直スライス用スモークパーサを接続する。

### Phase Py0 のスコープ境界（非目標 / 後続フェーズ移管）
- PEP 263 非 UTF-8 エンコーディング宣言（`# -*- coding: ... -*-`）のトランスコード、および Unicode NFKC 識別子正規化は Phase Py1 以降で対応する。
- 完全版 `src/peg/grammars/python312.peg`（PEP 617）および [`emit_scheme.scm`](../../../../src/peg/compiler/emit_scheme.scm) トークンモード、CPython `ast.dump` 差分オラクルは Phase Py1 で対応する。
- `L_py_hir` 脱糖、Python オブジェクトモデル、Managed Dialect 降格、ランタイム・`--frontend=python` / `proteus-py` 統合は Phase Py2〜Py5 で対応する。

---

## 2. トレーサビリティ / Traceability
- 関連設計書・既存基盤:
  - [DSN-33-11 多言語フロントエンド設計書（§4.5 Python 3.12 ロードマップ）](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md#45-python-312-フロントエンド--専用バイトコード-vm-アーキテクチャphase-py0vm-0vm-5py1)
  - [DSN-33-13 型付き機械語 LIR ＆ マルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-22 言語ワークベンチ ＆ Direct Cogen 設計書](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [CS-03 CPython 3.12 (C11) コンパイル実証](../../../case_studies/CS-03-cpython_312_c11_compilation.md)（C11 ビルド側の実証であり本 Issue とは別系統）
  - 参照・再利用基盤: [`src/peg/runtime.scm`](../../../../src/peg/runtime.scm)（Warth LR / 二重 CPS 規約）、[`src/core/binding.scm`](../../../../src/core/binding.scm)（`<binding>` / `make-binding` / `next-binding-id!`）
- 16 大専門エージェント・ガバナンス観点:
  - **PM / SA**: `MNG-01` に従い新規 `DSN-*` を乱立させず [DSN-33-11](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md) §4.5 へ統合、既存パイプラインと完全隔離
  - **PLC / SWD / IR**: Token-Stream PEG・PEP 701 状態機械・ASDL 準拠 AST・LEGB/PEP 709/PEP 695 意味解析の整合性
  - **SEC / QA / AUD**: CWE-20/400/674/117 Fail-Closed ガード、Zero-Gauche VM 検証、ホスト CPython 3.12.3 差分オラクル、既存回帰 `0 diff` 確認

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [`docs/issues/1461-python-3-12-frontend-preparation-token-peg-tokenizer-ast-legb.md`](1461-python-3-12-frontend-preparation-token-peg-tokenizer-ast-legb.md)（新規・本仕様書）
- [x] [`docs/issues/README.md`](../../README.md)（`1461` 行登録）
- [x] [`docs/designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md`](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)（§4.5 ＆ §6.1 追記）
- [x] [`src/peg/token_runtime.scm`](../../../../src/peg/token_runtime.scm)（新規: Token-Stream Packrat PEG ランタイム）
- [x] [`src/frontends/python/py_lang.scm`](../../../../src/frontends/python/py_lang.scm)（新規: `L_py_ast` 全 77 コンストラクタ＆ `verify-py-ast`）
- [x] [`src/frontends/python/tokenizer.scm`](../../../../src/frontends/python/tokenizer.scm)（新規: オフサイド規則・PEP 701 f-string トークナイザ）
- [x] [`src/frontends/python/scope_legb.scm`](../../../../src/frontends/python/scope_legb.scm)（新規: LEGB / PEP 709 / PEP 695 / PEP 572 スコープ解析）
- [x] [`src/frontends/python/frontend_prep.scm`](../../../../src/frontends/python/frontend_prep.scm)（新規: フロントエンド契約 ＆ 垂直スライス用スモークパーサ）
- [x] [`mk/sources.mk`](../../../../mk/sources.mk) / [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk) / [`Makefile`](../../../../Makefile)（`PEG_TOKEN_SOURCES` / `PYTHON_FRONTEND_PREP_SOURCES` / `test_python_prep` / `lint_sexpr` 配線）
- [x] [`tests/python/test_peg_token_runtime.scm`](../../../../tests/python/test_peg_token_runtime.scm)（新規: Token PEG 単体・Warth LR・セキュリティ）
- [x] [`tests/python/test_py312_tokenizer.scm`](../../../../tests/python/test_py312_tokenizer.scm)（新規: インデント・PEP 701・Fail-Closed 単体）
- [x] [`tests/python/test_py312_ast_and_legb.scm`](../../../../tests/python/test_py312_ast_and_legb.scm)（新規: AST 検証・LEGB/PEP 709/572/695・垂直スライス E2E）
- [x] [`tests/python/test_py312_cpython_tokenize_diff.sh`](../../../../tests/python/test_py312_cpython_tokenize_diff.sh)（新規: CPython 3.12 `tokenize.generate_tokens` 差分オラクル）

---

## 4. セキュリティ・運用制約 / Security & Operational Constraints

### 4.1 脅威モデルと Fail-Closed 防御
| 脅威 / CWE | リスク | 対策・定数上限（Fail-Closed） |
| :--- | :--- | :--- |
| **CWE-20** 不正入力・NUL バイト・混在インデント | 字句解釈の食い違い、パース不整合 | NUL バイト拒否、タブ/スペース混在 `TabError`、未一致デデント `IndentationError`、括弧不整合/未閉鎖 `SyntaxError`、不正行継続・不正数値リテラル（先頭ゼロ・`__`・末尾 `_`）の即時エラー返却 |
| **CWE-400** リソース枯渇 | 大量トークン、深いインデント/括弧/f-string 入れ子、PEG 再帰爆発 | `*py-tok-max-tokens* = 500000`、`*py-tok-max-indent-depth* = 100`、`*py-tok-max-bracket-depth* = 200`、`*py-tok-max-fstring-depth* = 32`、`*peg-tok-default-max-depth* = 2048`、`*peg-tok-max-expected* = 16` |
| **CWE-674** 非有界再帰 | 悪意ある深さ AST によるスタック溢れ | `verify-py-ast` で `*py-ast-max-depth* = 1024` 超過を Fail-Closed 拒否 |
| **CWE-117** ログ／診断インジェクション | 制御文字を含むソース/トークン文字列の診断出力混入 | `peg-tok:format-error` が `%peg-tok-sanitize-string` で制御文字を `?` へサニタイズ |

### 4.2 既存バイナリ隔離 ＆ 自己ホスティング制約
- **Wasm / 既存コンパイラ不変保証**: `PEG_TOKEN_SOURCES` および `PYTHON_FRONTEND_PREP_SOURCES` は `PASSES_LIB`・`WASM_COMPILER_SRCS`・`WASM_CODEGEN_PREVIEW_SRCS` に含めない（`proteus-boot` / `proteus-cc` / Wasm バジェット `+0 B`、`check_scheme_no_diff` **0 diff**）。
- **Proteus 自己ホスティング Scheme サブセット**: すべての新規 `.scm` は二項 `+`/`*`、1/2 引数 `-`、非 first-class `car`/`cdr`、ドット可変長禁止、`case-lambda` アリティ 6 以下、`lint_sexpr` 合格を遵守する。
- **Zero-Gauche 実行**: `verify_zero_gauche` を満たし、`test_python_prep` は `bin/proteus-vm`（x86-64 Linux 環境）で直接実行する（非 x86-64 環境のみ `$(RUN_SCHEME)` へフォールバック）。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1461-python-3-12-frontend-preparation`

### Step 1: 設計書・Issue 台帳整備
- [DSN-33-11](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md) に §4.5（Mermaid パイプライン図、Phase Py0〜Py5 ロードマップ、セキュリティ・リソース予算表）および §6.1 `#1461` 行を追記し、[README.md](../../README.md) へ登録する。

### Step 2: Token-Stream Packrat PEG ランタイム（[`src/peg/token_runtime.scm`](../../../../src/peg/token_runtime.scm)）
- **レコード定義**:
  - `<peg-token>`（9 フィールド: `kind`, `value`, `start`, `end`, `line`, `col`, `end-line`, `end-col`, `meta`）および位置変換 `peg-token-span-info` / `peg-token->source-span`。
  - `<tok-parse-context>`（16 フィールド）。レコードの 2 引数ミューテータは `tok-ctx-raw-memo-set!` とし、4 引数のメモ表操作 `tok-ctx-memo-set!` との名前衝突を回避する。
  - `<tok-memo-entry>`（`status`, `val`, `end-pos`, `growing?`, `lr-deps`）。
- **二重 CPS コンビネータ**: `peg-tok:kind` / `lit` / `kind+lit` / `soft-kw`（`NAME` かつ文字列一致）/ `pred` / `eof` / `cut` / `seq-list` / `seq` / `alt-list` / `alt`（cut 状態保存・コミット伝播）/ `opt` / `star`（ゼロ進行ガードで無限ループ防止）/ `plus` / `and` / `not` / `gather` / `map` / `rule`（Packrat メモ化 + Warth 直接・間接左再帰 seed-growing + CWE-400 深度上限）。
- **エントリポイント**: `peg-tok:parse-partial` / `peg-tok:parse-result` / `peg-tok:format-error`（CWE-117 サニタイズ）。

### Step 3: Python 3.12 正規 AST IR (`L_py_ast`) と検証器（[`src/frontends/python/py_lang.scm`](../../../../src/frontends/python/py_lang.scm)）
- 全ノードを統一表現 `(tag span arg1 ...)` とし、`*py-ast-valid-ctx* = '(load store del)` を定義する。
- CPython 3.12 `Python.asdl` に準拠する **計 77 コンストラクタ** を提供:
  - Module (3) / Statement (28: PEP 634 `py-match`、PEP 654 `py-try-star`、PEP 695 `py-type-alias` 含む) / Expression (27: PEP 572 `py-named-expr`、PEP 701 `py-joined-str`・`py-formatted-value` 含む) / Pattern (9) / Type Parameter (3: `TypeVar`/`ParamSpec`/`TypeVarTuple`) / Auxiliary (7)。
- `(verify-py-ast node)` がタグ・アリティ・`ctx`・子ノード型および CWE-674 深さ上限 `*py-ast-max-depth* = 1024` を再帰検証する。

### Step 4: Python 3.12 準拠トークナイザ（[`src/frontends/python/tokenizer.scm`](../../../../src/frontends/python/tokenizer.scm)）
- **キーワード表**: `*py312-keywords*`（全 35 予約語）、`*py312-soft-keywords*`（`"match"`, `"case"`, `"_"`, `"type"`）。
- **オフサイドルール・行継続**: `indent-stack` / `indent-styles` / `bracket-stack` を管理。CPython 3.12 `tokenize.generate_tokens` と完全一致させるため、`NEWLINE` / `NL` の終了位置は `(nl-line, (+ nl-col (string-length nl-str)))` とし、コメント専用行の `NL` 開始桁はコメント終了桁とする。
- **PEP 701 f-string 状態機械**:
  - フレーム（`%py-fs-make`）で `qch`, `triple?`, `raw?`, `expr-depth`, `in-spec?`, `saved-bdepth`, `spec-expr-depth` を管理。
  - `%py-in-fstring-expr?` は `(or (> spec-expr-depth 0) (and (> expr-depth 0) (not in-spec?)))` とし、書式指定 `:` 以降を確実にリテラル/入れ子式モードで走査する。
  - `{{` / `}}` は CPython 3.12 同様に 1 文字目までを `FSTRING_MIDDLE` として確定し 2 文字目をスキップする。入れ子 f-string、同一クォート、式内コメント/改行、`!r` 変換、`=` デバッグ式、辞書リテラル `{ {1: 2} }` に対応する。
- **公開 API**: `py312-tokenize-raw` / `py312-strip-trivia-tokens` / `py312-tokenize-file-text` / `py312-tokenize`。

### Step 5: LEGB / PEP 709 / PEP 695 スコープ解析器（[`src/frontends/python/scope_legb.scm`](../../../../src/frontends/python/scope_legb.scm)）
- `<py-scope>`（種別: `'py-module` / `'py-function` / `'py-class` / `'py-genexp` / `'py-type-params`）で [`src/core/binding.scm`](../../../../src/core/binding.scm) の `make-binding` / `next-binding-id!` / `binding-id` を再利用する。
- 2 パス解析 `py312-analyze-scopes`:
  - Pass 1: 宣言・参照収集。PEP 709（`list`/`set`/`dict` 内包表記）は新規スコープを作らず `inlined-comps` を加算し、反復変数に対する PEP 572 `:=` 再束縛とクラス内内包表記 `:=` を拒否。`py-gen-exp` は `'py-genexp` 子スコープを生成。PEP 695（`type` 文・ジェネリック `def`/`class`）は `'py-type-params` スコープで囲む。
  - Pass 2: モジュール直下 `nonlocal`・`global`+`nonlocal` 競合・仮引数 `global`/`nonlocal`・未定義 `nonlocal` を Fail-Closed 拒否し、捕捉時は `'py-class` をスキップして定義側を `'cell`、経由・参照側を `'free` へ昇格する。
- 参照 API: `py-scope-lookup-kind` / `py-scope-lookup-binding-id`。

### Step 6: フロントエンド契約 ＆ 垂直スライス用スモークパーサ（[`src/frontends/python/frontend_prep.scm`](../../../../src/frontends/python/frontend_prep.scm)）
- 宣言的契約 `*py312-frontend-contract*` を定義する。
- `make-py312-core-parser`（6 要素超の列は `peg-tok:seq-list` を使用）と統合エントリ `py312-parse-core-source`（tokenize → token PEG → `verify-py-ast` → `py312-analyze-scopes`）を実装する。

### Step 7: ビルド配線 ＆ テストスイート（`mk/` / `Makefile` / `tests/python/`）
- [`mk/sources.mk`](../../../../mk/sources.mk) に `PEG_TOKEN_SOURCES` / `PYTHON_FRONTEND_PREP_SOURCES` を定義（`PASSES_LIB` / `WASM_*_SRCS` からは隔離）。
- [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)・[`Makefile`](../../../../Makefile) に `test_python_prep` および `lint_sexpr` 登録を追加。
- 3 本の Zero-Gauche VM 単体/E2E テストと、ホスト Python 3.12+ との `tokenize.generate_tokens` 差分オラクル（UTF-8 hex 比較・全行桁一致）を整備する。

### 後続ロードマップ（別 Issue で段階実装）
| Phase | 主な内容 | 開始条件 / 出口基準 |
| :---: | :--- | :--- |
| **Py1** | `src/peg/grammars/python312.peg` 完全版（PEP 617）・`emit_scheme.scm` トークンモード・PEP 263/Unicode 正規化 | #1461 完了 / CPython 3.12 `ast.dump` 差分オラクル一致 |
| **Py2** | `L_py_hir` 脱糖・Python オブジェクトモデル・基本制御/クロージャの Managed Dialect 降格 | Py1 完了 / コア式・関数実行の差分一致 |
| **Py3** | クラス・C3 MRO・ディスクリプタ・例外（PEP 654 `except*`）・ジェネレータ/`yield from` | Py2 完了 / OOP・例外・ジェネレータ差分一致 |
| **Py4** | PEP 634 `match`/`case`・PEP 695 実行時オブジェクト・`async`/`await`（Synapse 統合）・インポート | Py3 完了 / 3.12 新構文・並行動作差分一致 |
| **Py5** | `--frontend=python` / `proteus-py` 統合・AOT/JIT/Wasm/Direct Cogen 連携・挙動差分回帰 | Py4 完了 / 主要テスト群 100% PASS |

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `src/peg/token_runtime.scm` および `src/frontends/python/*.scm` が Proteus 自己ホスティング Scheme サブセット準拠で `make USE_GOSH=0 -j4 lint_sexpr verify_zero_gauche verify_module_headers` を PASS すること
- [x] `make USE_GOSH=0 test_python_prep`（Zero-Gauche VM 上の 3 テストスイート＋ホスト Python 3.12 `tokenize` 差分オラクル）が 100% PASS すること
- [x] 既存の `test_peg_runtime` / `test_peg_compiler` / `test_peg_cpython_e2e` / `check_scheme_no_diff` に退行がないこと（0 diff）
- [x] 新規・更新 `.md` 文書の相対リンク検査が 0 エラーで PASS すること

---

## 7. 実装・検証サマリー / Implementation & Verification Summary
- **静的・衛生ゲート**: `make USE_GOSH=0 -j4 lint_sexpr verify_zero_gauche verify_module_headers` — **PASS**（`lint_sexpr`: **838 ファイル** balanced、`verify_zero_gauche`: 違反 **0**、`verify_module_headers`: エラー **0**）
- **Python 3.12 準備テスト**（`make USE_GOSH=0 test_python_prep`, `bin/proteus-vm` Zero-Gauche 実行）— **PASS**
  - [`test_peg_token_runtime.scm`](../../../../tests/python/test_peg_token_runtime.scm): **21/21 PASS**（プリミティブ・Span・Cut・Warth 直接/間接 LR・CWE-117・CWE-400 深度上限）
  - [`test_py312_tokenizer.scm`](../../../../tests/python/test_py312_tokenizer.scm): **39/39 PASS**（インデント・行継続・予約語/ソフトキーワード・数値/文字列・PEP 701 f-string・Fail-Closed エラー）
  - [`test_py312_ast_and_legb.scm`](../../../../tests/python/test_py312_ast_and_legb.scm): **27/27 PASS**（`verify-py-ast`・CWE-674・LEGB/cell/free・クラススコープスキップ・PEP 709/572/695・垂直スライス E2E）
  - [`test_py312_cpython_tokenize_diff.sh`](../../../../tests/python/test_py312_cpython_tokenize_diff.sh): **10/10 MATCH**（ホスト Python 3.12.3 `tokenize.generate_tokens` と計 **307 トークン** の種別・UTF-8 hex・開始/終了行桁が完全一致）
- **既存回帰・不変性**: `make test_peg_runtime test_peg_compiler test_peg_cpython_e2e check_scheme_no_diff` — **PASS**（`check_scheme_no_diff`: **0 diff lines**）
- **Markdown 相対リンク検査**: `DSN-33-11` および本 Issue ファイル — **PASS**（0 errors）
- **状態**: `Closed`（完了日: `2027-01-02`、Phase Py0 実装・検証完了・`docs/issues/closed/1000-1499/` へアーカイブ済み）。
