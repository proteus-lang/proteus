---
ID: 1467
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Python 3.12 完全 PEG 文法（python312.peg / PEP 617）・emit_scheme.scm トークンモード・PEP 263/NFKC ＆ ast.dump 差分オラクル（Phase Py1） (ID: 1467)

## 1. 概要 / Summary
[Issue #1461](closed/1000-1499/1461-python-3-12-frontend-preparation-token-peg-tokenizer-ast-legb.md)（Phase Py0）で構築した Token-Stream PEG ランタイム（[`src/peg/token_runtime.scm`](../../src/peg/token_runtime.scm)）・Python 3.12 トークナイザ（[`tokenizer.scm`](../../src/frontends/python/tokenizer.scm)）・`L_py_ast`（[`py_lang.scm`](../../src/frontends/python/py_lang.scm)）の上に、**完全版 Python 3.12 パーサ（Phase Py1）** を完成させ、[Issue #1468](1468-python-3-12-bytecode-compiler-pyc-serializer-and-proteus-py-driver.md) のバイトコードコンパイラへ完全な `L_py_ast` を供給する。

対象範囲:
1. **`src/peg/grammars/python312.peg` 完全版（PEP 617 / CPython 3.12 `Grammar/python.gram` 準拠）**: 全文・式・内包表記・`match`/`case`（PEP 634）・`except*`（PEP 654）・`type` 文／ジェネリック（PEP 695）・PEP 701 f-string・walrus（PEP 572）・位置専用／キーワード専用引数。
2. **[`src/peg/compiler/emit_scheme.scm`](../../src/peg/compiler/emit_scheme.scm) トークンモード拡張**: 文字ストリーム出力（既存 C99・`peg_meta.peg`）をビット完全一致のまま維持しつつ、Direct-Style トークンパーサ `src/frontends/python/generated_python312_parser.scm` を決定論的生成＋鮮度ゲート化する。
3. **Phase Py0 からの引き継ぎ項目**: PEP 263 非 UTF-8 エンコーディング宣言（`# -*- coding: ... -*-`）のデコード、および識別子 Unicode NFKC 正規化。
4. **CPython 3.12.3 `ast.dump()` 差分パーサオラクル**: 生成した `L_py_ast` を `ast.dump` 互換形式へシリアライズし、ホスト Python 3.12.3 と網羅突合する。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-11 多言語フロントエンド設計書（§4.5 Phase Py1）](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md#45-python-312-フロントエンド--専用バイトコード-vm-アーキテクチャphase-py0vm-0vm-5py1)
  - [DSN-33-22 言語ワークベンチ ＆ Direct Cogen 設計書](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 前提 Issue:
  - [Issue #1461 (Phase Py0: Python 3.12 フロントエンド受け入れ基盤)](closed/1000-1499/1461-python-3-12-frontend-preparation-token-peg-tokenizer-ast-legb.md)
- 後続 Issue:
  - [Issue #1468 (Phase VM-5: バイトコードコンパイラ・`proteus-py` 統合)](1468-python-3-12-bytecode-compiler-pyc-serializer-and-proteus-py-driver.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/peg/grammars/python312.peg`（新規: CPython 3.12 `python.gram` 準拠完全文法）
- [ ] [src/peg/compiler/emit_scheme.scm](../../src/peg/compiler/emit_scheme.scm)（拡張: オプション `(input-mode . token)` 追加、既定 `'char` 不変）
- [ ] `src/frontends/python/generated_python312_parser.scm`（自動生成）
- [ ] `scripts/generate_python312_parser.scm`（新規: 決定論的生成＋鮮度ゲート）
- [ ] [src/frontends/python/tokenizer.scm](../../src/frontends/python/tokenizer.scm)（拡張: PEP 263 / Unicode NFKC）
- [ ] [mk/sources.mk](../../mk/sources.mk) / [mk/test_compiler.mk](../../mk/test_compiler.mk) / [Makefile](../../Makefile)（`generate_python312_parser`・`test_python_parser` 配線）
- [ ] `tests/python/test_py312_ast_dump_diff.sh`（新規: CPython 3.12.3 `ast.dump()` 差分オラクル）
- [ ] [docs/designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)（§3 に `emit_scheme.scm` トークンストリーム出力モード ＆ `python312.peg` 鮮度ゲート仕様を追記）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1467-python-3-12-full-peg-grammar-and-ast-oracle`

> （`polish-issue` フェーズで PEP 263 許可エンコーディング範囲・CWE-400 生成サイズ／再帰上限を確定予定）

1. `emit_scheme.scm` に opt-in トークンモードを追加し、既存 `generated_c99_parser.scm` / `generated_meta_parser.scm` のビット完全一致を確認する。
2. `src/peg/grammars/python312.peg` と `scripts/generate_python312_parser.scm` を整備し、`L_py_ast` 生成＋`verify-py-ast` 接続・鮮度チェックゲートを追加する。
3. `tokenizer.scm` に PEP 263 デコードと Unicode NFKC 正規化を追加する。
4. ホスト Python 3.12.3 の `ast.dump()` 差分オラクルで文法網羅性を検証する。
5. 実装時に [DSN-33-22](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) §3 へ `emit_scheme.scm` トークンストリーム出力モードと `python312.peg` 鮮度ゲート仕様を追記する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `generated_python312_parser.scm` の決定論的再生成・鮮度ゲートが PASS し、既存 `test_c99_generated_parser_freshness` / `test_peg_meta_parser_freshness` がビット完全一致を維持すること
- [ ] PEP 263 エンコーディング宣言および Unicode NFKC 識別子正規化が動作し、不正エンコーディング・NUL・深度超過が Fail-Closed 拒否されること
- [ ] Python 3.12 構文網羅コーパスで `ast.dump()` 差分オラクルが 100% 一致すること
- [ ] `lint_sexpr` / `verify_zero_gauche` / `verify_module_headers` / `check_scheme_no_diff`（0 diff）および `test_python_parser` が PASS すること
- [ ] [DSN-33-22](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) §3 にトークンストリーム出力モード仕様が追記されていること
