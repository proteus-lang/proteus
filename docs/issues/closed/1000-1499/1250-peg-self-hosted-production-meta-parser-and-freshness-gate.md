---
ID: 1250
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] PEG 本番パーサの自己生成版置換および鮮度検証ゲート追加 (ID: 1250)

## 1. 概要 / Summary
現在の本番 `PEG_SOURCES`（[sources.mk](../../../../mk/sources.mk)）は手書き CPS コンビネータ版の [parser.scm](../../../../src/peg/compiler/parser.scm) を引き続き使用しており、自己生成された Direct-Style パーサ（`peg_meta_stage1.scm`）は `test_peg_self_hosting` 内でしか利用されていない。
C99 フロントエンドの [generate_c99_parser.scm](../../../../scripts/generate_c99_parser.scm) / `test_c99_generated_parser_freshness` と同型の仕組みを PEG 本体にも導入し、本番経路の `parse-peg-grammar` をコミット済み自己生成版 [generated_meta_parser.scm](../../../../src/peg/compiler/generated_meta_parser.scm) へ切り替えることで、CPS クロージャ生成オーバーヘッドの排除と本番完全セルフホスト化・鮮度検証ゲートを確立する。

※ 本番切替を阻害していた 2 件のパリティバグ（`peg-ds:meta-opt-lead-pipe` の先頭 `/` 誤消費、`%peg-cst-primary->ast` の非否定 `[expr]` 誤判定）を先行修正し、全 17 文法で AST パリティ一致を確認済み。全体差分オラクルテスト拡充は [1251-peg-meta-grammar-parity-and-differential-oracle.md](../../1251-peg-meta-grammar-parity-and-differential-oracle.md) で継続管理する。

---

## 2. トレーサビリティ / Traceability
- 関連資料: DSN-33-04 §3.2, DSN-33-22, Issue #894, Issue #948, Issue #949
- 関連 Issue: [1251-peg-meta-grammar-parity-and-differential-oracle.md](../../1251-peg-meta-grammar-parity-and-differential-oracle.md)（全体差分オラクルテスト）, [1254-peg-self-hosting-zero-gauche-ci-gate.md](../../1254-peg-self-hosting-zero-gauche-ci-gate.md)（CI 統合）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [generated_meta_parser.scm](../../../../src/peg/compiler/generated_meta_parser.scm)（新規生成・コミット: `37,557 B`, SHA-256 `98be96cf0574799eda24315ee1c04e7378ad20c9142b006b516cb05b9445f020`）
- [x] [generate_peg_meta_parser.scm](../../../../scripts/generate_peg_meta_parser.scm)（新規作成）
- [x] [runtime.scm](../../../../src/peg/runtime.scm)（`peg-ds:meta-opt-lead-pipe` の先頭 `/` 誤消費バグ修正）
- [x] [emit_scheme.scm](../../../../src/peg/compiler/emit_scheme.scm)（`peg-meta-emit-options` ヘルパー追加、`%peg-cst-primary->ast` の非否定 `[expr]` 再パース修正）
- [x] [parser.scm](../../../../src/peg/compiler/parser.scm)（`parse-peg-grammar` を自己生成版 `peg-meta-parse` + `peg-meta-cst->ast` へ切替、旧版を `parse-peg-grammar-bootstrap` として保持）
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)（`parse-peg-grammar-bootstrap` / `peg-meta-emit-options` / `*peg-meta-cc-0*` / 37 `peg-meta-*` ルール / `peg-meta-parse-partial` / `peg-meta-parse` 公開、`peg:meta-*` 公開維持）
- [x] [sources.mk](../../../../mk/sources.mk)（`PEG_SOURCES` に `src/peg/compiler/generated_meta_parser.scm` を追加）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（`generate_peg_meta_parser`, `test_peg_meta_parser_freshness`, `lint_sexpr`, `test_peg` 更新）
- [x] [Makefile](../../../../Makefile)（`.PHONY` ターゲット追加）
- [x] [test_peg_self_hosting.scm](../../../../tests/peg/test_peg_self_hosting.scm)（`parse-peg-grammar` vs `parse-peg-grammar-bootstrap` 一致・`peg-meta-emit-options` 利用・コミット済みファイル完全一致検証追加）

---

## 4. セキュリティ・制約考慮 / Security & Constraints
- **CWE-22 パストラバーサル防止**: [generate_peg_meta_parser.scm](../../../../scripts/generate_peg_meta_parser.scm) は必ず `write-peg-file->scheme!`（`%peg-validate-output-path!`）経由で `src/peg/compiler/generated_meta_parser.scm` を書き出す。
- **自己ホスティングサブセット・決定論性**: 生成された `src/peg/compiler/generated_meta_parser.scm` は `make lint_sexpr`（2 引数 `+`/`*`、first-class `car`/`cdr` 禁止、CPS コンビネータ 0 件、ローカル `set!` 0 件）を通過し、再生成および Stage 1 == Stage 2 で SHA-256 バイト完全一致すること。
- **ロード順序・互換性**: [codegen.scm](../../../../src/peg/compiler/codegen.scm) が `peg:meta-ws`, `peg:meta-ident`, `peg:meta-string-lit`, `peg:meta-regex-lit`, `peg:meta-char-class`, `peg:meta-action-block`, `tok` に依存し、[c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) もこれらをエクスポートしているため、`parser.scm` 内の `peg:meta-*` ヘルパーおよび `parse-peg-grammar-bootstrap`（差分検証用参照オラクル）は削除せず維持する。
- **Scheme コード生成不変性・不動点**: `make check_scheme_no_diff` 0 diff および `./bootstrap.sh`（`stage2 == stage3`）を必須ゲートとする。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1250-peg-self-hosted-production-meta-parser`

1. **`peg-meta-emit-options` の定義**（[emit_scheme.scm](../../../../src/peg/compiler/emit_scheme.scm)）:
   - `c99-emit-scheme-options` と同型に `'((prefix . "peg-meta-"))` を返す `(peg-meta-emit-options)` を定義する（#1251 で追加されるオプションがあれば SSOT として集約）。
2. **生成スクリプト作成**（[generate_peg_meta_parser.scm](../../../../scripts/generate_peg_meta_parser.scm)）:
   - [generate_c99_parser.scm](../../../../scripts/generate_c99_parser.scm) に倣い、`src/peg/grammars/peg_meta.peg` から `src/peg/compiler/generated_meta_parser.scm` を `write-peg-file->scheme!` で生成し、`[PASS] Generated Direct-Style MetaGrammar parser` を出力する。
3. **Makefile ターゲット追加**（[test_compiler.mk](../../../../mk/test_compiler.mk), [Makefile](../../../../Makefile)）:
   - `generate_peg_meta_parser`: `scripts/generate_peg_meta_parser.scm` を実行し、`$(LINT_SEXPR_CMD) src/peg/compiler/generated_meta_parser.scm` を通す。
   - `test_peg_meta_parser_freshness`: コミット済みファイルを `build/generated_meta_parser.bak.scm` へ退避し、再生成後に `diff -u` でバイト完全一致・`lint_sexpr`・CPS/ローカル `set!` 0 件を検証する。
   - `test_peg` 依存に `test_peg_meta_parser_freshness` を追加し、`Makefile` の `.PHONY` に両ターゲットを登録する。
4. **自己生成物のコミットと `PEG_SOURCES` 登録**（[sources.mk](../../../../mk/sources.mk)）:
   - `make generate_peg_meta_parser` で `src/peg/compiler/generated_meta_parser.scm` を生成・コミットする。
   - `PEG_SOURCES` で `src/peg/compiler/emit_scheme.scm` の後に `src/peg/compiler/generated_meta_parser.scm` を配置する。
   - `lint_sexpr` 対象リストに `scripts/generate_peg_meta_parser.scm` を追加する（`generated_meta_parser.scm` は `$(PEG_SOURCES)` 経由で対象）。
5. **本番 `parse-peg-grammar` 切替とエクスポート同期**（[parser.scm](../../../../src/peg/compiler/parser.scm), [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)）:
   - 旧 `parse-peg-grammar` を `parse-peg-grammar-bootstrap` として残し、差分検証・ブートストラップ参照用オラクルとする。
   - 本番 `parse-peg-grammar` を `(peg-meta-cst->ast (peg-meta-parse text))` へ切り替える。
   - `src/core/c_driver_module_header.scm` に `parse-peg-grammar-bootstrap` / `peg-meta-emit-options` / `*peg-meta-cc-0*` / 37 `peg-meta-*` ルール / `peg-meta-parse-partial` / `peg-meta-parse` をエクスポート追加し、既存 `peg:meta-*` エクスポートを維持する。
6. **検証**:
   - `make generate_peg_meta_parser test_peg_meta_parser_freshness`
   - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_peg test_c99_peg_grammar test_futamura_projection test_workbench_cogen test_scheme_subset_interp`
   - `make -j4 proteus-cc && make test_proteus_cc_native`
   - `make check_scheme_no_diff && ./bootstrap.sh && bash .githooks/pre-commit`

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `make generate_peg_meta_parser` および `make test_peg_meta_parser_freshness` が 0 diff で PASS（Stage 1 == Stage 2 SHA-256 完全一致）。
- [x] `src/peg/compiler/generated_meta_parser.scm` が `make lint_sexpr` を通過し、CPS コンビネータ（`peg:seq` 等）・ローカル `set!` が 0 件。
- [x] 本番 `parse-peg-grammar` が自己生成版 `peg-meta-parse` + `peg-meta-cst->ast` 経由で動作し、`codegen.scm` 互換性・`c_driver_module_header.scm` エクスポートが維持されている。
- [x] `make test_peg test_c99_peg_grammar test_futamura_projection test_workbench_cogen`（＋ `test_scheme_subset_interp`）が 100% PASS。
- [x] `make check_scheme_no_diff`（0 diff）および `./bootstrap.sh`（`stage2 == stage3` 不動点一致）が PASS。

---

## 7. 検証結果 / Verification Results (2026-12-26)
- **自己生成メタパーサ決定論・不動点**:
  - `src/peg/compiler/generated_meta_parser.scm`: `37,557 B`, SHA-256 `98be96cf0574799eda24315ee1c04e7378ad20c9142b006b516cb05b9445f020`
  - `build/peg_meta_stage1.scm` / `build/peg_meta_stage2.scm`: いずれも SHA-256 `98be96cf0574799eda24315ee1c04e7378ad20c9142b006b516cb05b9445f020`（3 者バイト完全一致）
  - `make generate_peg_meta_parser test_peg_meta_parser_freshness`: 0 diff PASS、`lint_sexpr` PASS、CPS コンビネータ 0 件・ローカル `set!` 0 件
- **回帰・E2E テスト**:
  - `make test_peg`: PASS（`test_peg_meta_parser_freshness` / `runtime` / `compiler` / `self_hosting` / `emit_scheme` / `self_hosting_aot` / `cpython_e2e` / `grammars` / `c99_peg_grammar` 全件）
  - `make test_c99_peg_grammar`: PASS（`test_c99_generated_parser_freshness` 0 diff 含む）
  - `make test_futamura_projection test_workbench_cogen test_scheme_subset_interp`: PASS（`test_scheme_subset_interp` 50/50）
  - `make -j4 proteus-cc && make test_proteus_cc_native`: PASS（`c99_frontend` モジュール AOT ビルド・リンク、33 Lua TU SHA-256 一致、Lua 5.4.7 公式テスト `all.lua` + `big.lua` PASS、ベンチマーク `18.53x` / `18.49x` 高速化）
- **静的ゲート・コード生成不変性・不動点**:
  - `make verify_zero_gauche`: PASS
  - `make lint_sexpr`: PASS（671 ファイル）
  - `make test_lint_sexpr`: PASS（27 テスト）
  - `make test_r7rs_traceability`: PASS（100%）
  - `make check_scheme_no_diff`: PASS（0 diff lines, baseline=`88c2e5a`）
  - `./bootstrap.sh`: PASS（全 14 モジュール・`proteus_kernel_stdlib`・`stage2-modular == stage3-modular` SHA-256 `7c725398dcaeec255bcd9f792e794891c5aaa0fbf2c5e0658746096fa00712e2` 完全一致）
  - `bash .githooks/pre-commit`: PASS（3/3 ゲート、`verify_public_claims.py --check` / `verify_pages_site.py` / residual `ulisp` チェック）
