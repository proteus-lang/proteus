---
ID: 1252
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] peg_meta.peg の旧 Python アクション撤廃および Scheme セマンティックアクション生成対応 (ID: 1252)

## 1. 概要 / Summary
従来の [peg_meta.peg](../../../../src/peg/grammars/peg_meta.peg) に残存していた旧 Python 時代の `@header { import re ... }` および全ルールの Python アクションコードを完全に削除し、純粋文法（Pure Grammar、`2,500 B` / 38 ルール）として整理した。
あわせて [emit_scheme.scm](../../../../src/peg/compiler/emit_scheme.scm) を拡張し、既定 `'none`（Default-Deny）で後方互換を維持したまま、明示的 Opt-In（`(action-lang . scheme)`）時のみ厳格な S 式バリデーション（CWE-94 / CWE-400 / Proteus サブセット）を通過した Scheme セマンティックアクションを Direct-Style コードへ展開できるようにした。

---

## 2. トレーサビリティ / Traceability
- 関連資料: DSN-25, DSN-33-04 §3.2, Issue #894, Issue #948
- 関連 Issue: [1250-peg-self-hosted-production-meta-parser-and-freshness-gate.md](1250-peg-self-hosted-production-meta-parser-and-freshness-gate.md), [1251-peg-meta-grammar-parity-and-differential-oracle.md](1251-peg-meta-grammar-parity-and-differential-oracle.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [peg_meta.peg](../../../../src/peg/grammars/peg_meta.peg)（Phase 1: 旧 Python `@header` および全 `{ ... }` 本文撤去、`5,307 B` → `2,500 B` / 38 ルール）
- [x] [emit_scheme.scm](../../../../src/peg/compiler/emit_scheme.scm)（Phase 2: `action-lang` / `allowed-action-ops`、CWE-94 バリデータ、%emit-scheme-action-expr 実装）
- [x] [runtime.scm](../../../../src/peg/runtime.scm)（`%peg-has-closing-sq-on-line?` 追加、`peg-ds:meta-action-block` で Scheme クォート `'` と Python `'...'` を両立）
- [x] [parser.scm](../../../../src/peg/compiler/parser.scm)（`peg:meta-action-block` で同じ `%peg-has-closing-sq-on-line?` を適用）
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)（新規ヘルパー 13 シンボル公開）
- [x] [test_peg_emit_scheme.scm](../../../../tests/peg/test_peg_emit_scheme.scm)（Group 5: Default-Deny・正例 2 種・`allowed-action-ops`・CWE-94 負例 21 件）
- [x] [test_peg_self_hosting.scm](../../../../tests/peg/test_peg_self_hosting.scm)（Phase 1 監査: `peg_meta.peg` の `import ` / `def ` / `return ` 0 件アサート）

---

## 4. セキュリティ脅威分析 / Security Threat Model (CWE-94)
- **実装済み対策**:
  1. **Default-Deny（既定 `'none`）**: `opts` に `(action-lang . scheme)` が明示されない限り `{ ... }` を無視。不正な `action-lang` 値（例: `'python`）は即座にエラー。
  2. **明示的 Opt-In（`(action-lang . scheme)`）**: `open-input-string` + `read` で単一 S 式を読み取り、空入力・構文エラー・後続余剰トークンをすべて拒否。
  3. **厳格な S 式バリデーション（拒否リスト + 許可リスト + サブセット）**:
     - `*emit-denied-action-syms*`: `define*`, `set!`, `eval`, `load`, `import`, `include*`, ファイル I/O, `%syscall`, `system`, `exit`, `parse-ctx-*-set!` 等を既定拒否。
     - `(allowed-action-ops . (...))`: 指定時は束縛変数以外の演算子を許可リスト制限。
     - 不正リスト（ドット対）・2 引数以外の `+`/`*`・第一級 `car`/`cdr`・ネスト深さ > 128（CWE-400）を決定論的に拒否。
  4. **レキシカルスコープ隔離**: 名前付きキャプチャ（`name=expr`）および `$val` をアクション式を包むローカル `(let ...)` にのみ束縛（グローバル変更・ローカル `set!` ゼロ）。
  5. **Scheme クォート `'` の安全走査**: `%peg-has-closing-sq-on-line?` が `\n`, `\r`, `{`, `}` で停止するため、Scheme の `'add` / `'(...)` を正しく扱いながら Python 文字列リテラル（`sql_expr.peg` の `replace('""', '"')` 等）との互換性も 100% 維持。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] [peg_meta.peg](../../../../src/peg/grammars/peg_meta.peg) に Python コード（`import `, `def `, `return `）が 0 件。
- [x] 既定 `(action-lang . none)` で既存全テスト（`test_peg_emit_scheme`, `test_c99_generated_parser_freshness`）が後方互換 100% PASS。
- [x] `(action-lang . scheme)` で生成されたコードが `make lint_sexpr`（CPS 0 件・ローカル `set!` 0 件）を通過し期待通り動作する（`scalc`: `42`, `70`, `90`, `65` / `sast`: `(add 1 (mul 2 3))`）。
- [x] CWE-94 負例テスト（`eval` / `load` / `set!` / `define` / `import` / `open-output-file` / `delete-file` / `%syscall` / `system` / 間接参照 / 壊れた S 式 / 非 2 引数 `+`/`*` / 第一級 `car`/`cdr` / 非対応 `action-lang`）がすべて決定論的に拒否される。
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_peg` が 100% PASS。

---

## 6. 検証結果 / Verification Results (2026-12-26)
- **Phase 1 純粋文法化 & 不動点**:
  - `src/peg/grammars/peg_meta.peg`: `5,307 B` → **`2,500 B`**（`-52.9%`、38 ルール、Python コード 0 件）
  - `src/peg/compiler/generated_meta_parser.scm`: `35,350 B`, SHA-256 `fbbe4e35cbd6700692d3d94bc116d5348ebc173bab566cf2e8ab3477e06ca101`（`peg_meta_stage1.scm` / `peg_meta_stage2.scm` と 3 者完全一致）
  - `make generate_peg_meta_parser test_peg_meta_parser_freshness`: PASS（0 diff、CPS/ローカル `set!` 0 件）
- **Phase 2 Scheme アクション & 回帰テスト**:
  - `make test_peg`: PASS（`test_peg_emit_scheme` Group 5 全件、`test_peg_self_hosting` 17/17 + Python 0 件、`test_peg_self_hosting_aot` `META_AOT_OK 7 38 2500` & `scheme_action_calc.peg.scm` `lint_sexpr` 通過）
  - `make test_c99_peg_grammar test_futamura_projection test_workbench_cogen test_scheme_subset_interp`: PASS（`test_c99_generated_parser_freshness` 0 diff、`test_scheme_subset_interp` 50/50）
  - `make -j4 proteus-cc && ./bin/proteus-cc --version`: PASS（`proteus-cc (Proteus C99/GNU GCC compatible) 13.0.0`）
- **静的ゲート・コード生成不変性・不動点**:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability check_scheme_no_diff`: PASS（`lint_sexpr` 671 ファイル、`test_lint_sexpr` 27 件、`check_scheme_no_diff` 0 diff lines vs `795408d`）
  - `./bootstrap.sh`: PASS（全 14 モジュール・`stage2-modular == stage3-modular` SHA-256 `7c725398dcaeec255bcd9f792e794891c5aaa0fbf2c5e0658746096fa00712e2` 完全一致）
  - `bash .githooks/pre-commit`: PASS（3/3 ゲート）
