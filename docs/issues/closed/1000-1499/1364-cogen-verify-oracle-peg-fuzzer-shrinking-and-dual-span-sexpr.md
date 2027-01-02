---
ID: 1364
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] Direct Cogen --verify-oracle × PEG 反転ファザー × SRFI 252 Shrinking 統合（最小反例＋DualSourceSpan 構造化 S 式診断ループ） (ID: 1364)

## 1. 概要 / Summary
現行の Direct Cogen 自動差動オラクル `--verify-oracle`（[cogen.scm](../../../../src/workbench/cogen.scm) `cogen-run-differential-oracle!` / [Issue #1137](1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)）は、指定された単一入力ソースに対して LCG 乱数で変数環境ベクトルを振る実装に留まっている。

一方で Proteus にはすでに **`.peg` 文法反転ファザー（[fuzzer.scm](../../../../src/peg/fuzzer.scm): `peg-compute-grammar-min-heights` / `peg-fuzz-generate` / [Issue #996](../0500-0999/996-implement-self-dast-peg-fuzzing-triple-oracle-and-shrinking.md)）**、**SRFI 252 準拠 Shrinking 機構（[shrinker.sld](../../../../lib/proteus/property/shrinker.sld): `shrink-ddmin-list` / `shrink-scalar-int` / `shrink-failing-case` / [Issue #1179](1179-implement-proteus-property-extensions-and-shrinker-integration.md)）**、および **`DualSourceSpan` 診断テーブル（[diagnostic.scm](../../../../src/core/diagnostic.scm): `diagnostic-set-dual-span!`）** が揃っているが、`--verify-oracle` に統合されていない。

本 Issue では `--verify-oracle` へ PEG 反転ファザー＋SRFI 252 Shrinking を統合し、最小反例・`DualSourceSpan`（ゲスト行/列＋評価器行/列）を `--diag-format=sexpr` の `(diagnostic ...)` で出力する AI 自己修復閉ループを完成させる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-22 言語ワークベンチ・インタプリタ生成アーキテクチャ](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [fuzzer.scm](../../../../src/peg/fuzzer.scm)
  - [shrinker.sld](../../../../lib/proteus/property/shrinker.sld)
  - [test_cogen_verify_oracle.sh](../../../../tests/workbench/test_cogen_verify_oracle.sh)
  - [Issue #996 (Self-DAST PEG Fuzzing Triple Oracle & Shrinking)](../0500-0999/996-implement-self-dast-peg-fuzzing-triple-oracle-and-shrinking.md)
  - [Issue #1137 (Unify Axiom AI Repair Protocol & Cogen Differential Oracle)](1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)
  - [Issue #1179 (Proteus Property Extensions & Shrinker Integration)](1179-implement-proteus-property-extensions-and-shrinker-integration.md)
- 連携 Issue:
  - [Issue #1348 (Axiom 信頼境界仕様 ＆ 統一 AI 自己修復 (diagnostic ...) プロトコル)](1348-axiom-trust-boundary-specification-staged-adoption-and-interactive-diagnostics.md)
  - [Issue #1361 (自律 AI スーパーオプティマイザ CLI ＆ 反例修復ループ)](1361-axiom-equiv-autonomous-superopt-cli-and-oracle-repair-loop.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [cogen.scm](../../../../src/workbench/cogen.scm)
- [x] [fuzzer.scm](../../../../src/peg/fuzzer.scm)（フックブリッジ `cogen-register-peg-fuzzer-hook!` 経由で連携検証）
- [x] [shrinker.sld](../../../../lib/proteus/property/shrinker.sld)（フックブリッジ `cogen-register-shrinker-hook!` および `proteus-vm` スタンドアロン相互運用検証）
- [x] [diagnostic.scm](../../../../src/core/diagnostic.scm)（既存の `%build-diagnostic-sexpr` による `(dual-span ...)` 出力を確認・再利用）
- [x] [driver.scm](../../../../src/driver/driver.scm)
- [x] [module_header.scm](../../../../src/core/module_header.scm)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [test_cogen_oracle_fuzz_shrink.scm](../../../../tests/workbench/test_cogen_oracle_fuzz_shrink.scm)（新規）
- [x] [test_cogen_oracle_fuzz_shrink.sh](../../../../tests/workbench/test_cogen_oracle_fuzz_shrink.sh)（新規）

---

## 4. セキュリティ・脅威モデルと設計制約 / Security & Constraints
- **CWE-20（CLI 引数バリデーション）**:
  - `--oracle-seed <N>`（厳格な整数パース）および `--oracle-cases <N>`（`[1..1000]` クランプ）は、不正値・欠損値を `COGEN-ORACLE-ARG`（終了コード `1`）で Fail-Closed 拒否する。
- **CWE-400（ファズ生成・縮約リソース枯渇 DoS）**:
  - 生成プログラム深度上限（`*cogen-oracle-max-gen-depth* = 8`）、式長上限（`*cogen-oracle-max-expr-len* = 512`）、縮約ステップ上限（`*cogen-oracle-max-shrink-steps* = 128`）、ケース数上限（`1000`）を Fail-Closed 強制する。
- **モジュール境界 ＆ Wasm Preview 予算**:
  - [cogen.scm](../../../../src/workbench/cogen.scm) は `COMPILER_BASE_EVAL`（`proteus-codegen-preview.wasm < 7.5 MiB`、現状 `7.30 MiB`）に含まれ、[fuzzer.scm](../../../../src/peg/fuzzer.scm) は `PEG_SOURCES`、[shrinker.sld](../../../../lib/proteus/property/shrinker.sld) は外部 R7RS ライブラリである。そのため `cogen.scm` 側のコア生成・縮約ロジックは `PEG_SOURCES` へのハード依存なしにコンパクト・自己完結で実装し、フック／ブリッジ（`cogen-register-peg-fuzzer-hook!` / `cogen-register-shrinker-hook!`）経由でフル `fuzzer.scm`・`(proteus property shrinker)` 連携をテスト保証する。
- **セルフホスト規約 ＆ 不変性**:
  - `lint_sexpr`、`verify_module_headers`、`verify_zero_gauche`、`check_scheme_no_diff`（0 diff）を厳守する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1364-cogen-oracle-peg-fuzz-shrinking`

1. **決定論的シード付き文法反転生成器 ＆ フック統合（[cogen.scm](../../../../src/workbench/cogen.scm)、[fuzzer.scm](../../../../src/peg/fuzzer.scm)、[driver.scm](../../../../src/driver/driver.scm)）**:
   - [driver.scm](../../../../src/driver/driver.scm) に `*cli-cogen-oracle-fuzz-grammar*`、`*cli-cogen-oracle-seed*`（既定 `20261220`）、`*cli-cogen-oracle-cases*`（既定 `100`、`[1..1000]` クランプ）および CWE-20 Fail-Closed な `--oracle-fuzz-grammar` / `--oracle-seed <N>` / `--oracle-cases <N>` CLI オプションを追加する。
   - 決定論的シード付きゲスト式生成器 `cogen-oracle-generate-from-grammar`（`%cogen-extract-peg-rules` 連携＋フル `.peg` AST 最小導出高さ反転 `peg-fuzz-generate` を接続可能な `cogen-register-peg-fuzzer-hook!`）を実装し、境界整数・深ネスト・短絡論理・三項分岐・除算/剰余ガードを自動生成する。

2. **決定論的構造＆環境 Shrinker（[cogen.scm](../../../../src/workbench/cogen.scm)、[shrinker.sld](../../../../lib/proteus/property/shrinker.sld)）**:
   - 有界・単調な縮約器 `cogen-oracle-shrink-expr`（部分式置換・分岐崩壊・定数単純化・DDMin 風項削減）、`cogen-oracle-shrink-env`（整数環境値の `0` 方向縮約）、および `cogen-oracle-shrink-counterexample`（上限 `128` ステップ、同一シードで決定論的）を実装する。
   - `(proteus property shrinker)`（`shrink-failing-case` / `shrink-scalar-int` / `shrink-ddmin-list`）と接続可能な `cogen-register-shrinker-hook!` を提供し、単体テストで相互運用を検証する。

3. **統一 `DualSourceSpan` S 式診断ループ（[cogen.scm](../../../../src/workbench/cogen.scm)、[diagnostic.scm](../../../../src/core/diagnostic.scm)、[module_header.scm](../../../../src/core/module_header.scm)）**:
   - `cogen-run-differential-oracle!` および新規 `cogen-run-grammar-oracle!` が発行する全 `AXIOM-ORACLE-MISMATCH` 診断に、`diagnostic-set-dual-span!` で `<dual-source-span>`（ゲストファイル/行/列＋`%cogen-find-interp-entry-line` 由来のインタプリタ定義位置）を付与する。
   - `--diag-format=sexpr` の `(counterexample ...)` フィールドへ、最小縮約済み `guest-expr`・最小 `inputs` 環境・`reference-result`・`candidate-result`・`seed`・`shrink-steps` を決定論的 S 式として含める。
   - 新規公開シンボルを [module_header.scm](../../../../src/core/module_header.scm) に追記する。

4. **単体・E2E 検証スイート（`tests/workbench/test_cogen_oracle_fuzz_shrink.scm`、`tests/workbench/test_cogen_oracle_fuzz_shrink.sh`、[test_compiler.mk](../../../../mk/test_compiler.mk)）**:
   - 以下を検証する:
     - (a) 同一シードによる `.peg` 文法ファジングの決定論的再現性（[fuzzer.scm](../../../../src/peg/fuzzer.scm) フック統合含む）
     - (b) 意図的に注入した評価器／特化バグの `--verify-oracle --oracle-fuzz-grammar` 検出
     - (c) Shrinking による複雑な反例式・環境値の単調縮小（`(proteus property shrinker)` 連携含む）
     - (d) `--diag-format=sexpr` 出力が `(code AXIOM-ORACLE-MISMATCH)`・`(dual-span ...)`・`(counterexample ...)`・`(fix-hint ...)` を含む完全な S 式として再読込可能であること
     - (e) 不正な `--oracle-seed` / `--oracle-cases` に対する CWE-20 / CWE-400 Fail-Closed 拒否（`COGEN-ORACLE-ARG`）
   - `test_cogen_oracle_fuzz_shrink` を [test_compiler.mk](../../../../mk/test_compiler.mk) と `LINT_SEXPR_CMD` に登録する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `--verify-oracle --oracle-fuzz-grammar` が `.peg` 文法から合法ゲストコードを自動生成し、意図的に注入した評価器／特化バグを確実に検出すること
- [x] 検出された複雑な反例が Shrinking により最小再現ケースへ単調縮約され、同一シードで決定論的に再現すること
- [x] `--diag-format=sexpr` 出力に最小反例・期待値・実測値・`seed`・`shrink-steps`・`DualSourceSpan`（ゲスト位置＋評価器位置）が完全な S 式として含まれること
- [x] CWE-20（`COGEN-ORACLE-ARG`）および CWE-400（生成深度／式長／縮約ステップ／ケース数上限）の Fail-Closed ガードが機能すること
- [x] `proteus-codegen-preview.wasm < 7.5 MiB` が維持されること
- [x] 以下の全品質ゲートが PASS すること:
  - `make test_cogen_oracle_fuzz_shrink`、`make test_cogen_verify_oracle`、`make test_ai_repair_protocol`、`make test_workbench_cogen`
  - `make lint_sexpr`、`make verify_module_headers`、`make verify_zero_gauche`
  - `./bootstrap.sh`（`stage2 == stage3`）、`make -j4 jit cng vm`
  - `bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、`make test_verify_regression`

---

## 7. 検証サマリー / Verification Summary
- **3-Stage Bootstrap (`stage2 == stage3`)**: SHA-256 `0320973e282e1a014973592921255195c4b3cc7b6c4ce02d251867e949880c3c`（`bin/proteus-boot`: `16,156,352 B`、全 18 モジュール + `proteus_kernel_stdlib (.s/.o)` + 最終 ELF ビット完全一致）
- **Wasm Preview Size Budget**: `proteus-codegen-preview.wasm = 7,656,296 B`（`7.30 MiB < 7.5 MiB`、増分 `+2,765 B`、余裕 `+208,024 B / 203.1 KiB`、`test_proteus_codegen_preview_wasm_e2e` 全 8 グループ PASS）
- **テスト結果**:
  - `make test_cogen_oracle_fuzz_shrink`: 39/39 単体（`fuzzer.scm` フック / `shrink.scm` フック / `DualSourceSpan` S 式 / CWE-20・CWE-400）＋ 4/4 E2E（決定論的再現 / 不正 CLI 5 件拒否 / `proteus-vm` `(proteus property shrinker)` 相互運用）PASS
  - `make test_cogen_verify_oracle`: 4/4 PASS
  - `make test_ai_repair_protocol` / `make test_workbench_cogen`: PASS
  - `make test_r7rs_traceability`: 203 `.sld` / 86 `.scm` 100% PASS
  - `make sync_public_claims && make verify_public_claims`: PASS
  - `SKIP_STATIC_GATES=1 make test_fast`: PASS（`check_scheme_no_diff`: 0 diff）
  - `make test_verify_regression`: 73/73 PASS
  - `make -j3 lint_sexpr verify_module_headers verify_zero_gauche`: PASS（819 ファイル、0 エラー）
