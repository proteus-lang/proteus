---
ID: 1106
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-13
---

# [FEAT/ENH] Phase 1: Tier 1 小規模コード生成・検証 Python スクリプト群の Proteus Scheme 移行 (ID: 1106)

## 1. 概要 / Summary
外部プロセス管理や大規模な OS 拡張を必要としない Tier 1 の自己完結型 Python スクリプト 4 本（`scripts/embed_c99_grammar.py`、`scripts/verify_concurrency_regression.py`、`scripts/gen_ubfree_c99.py`、`scripts/gen_sysv_abi_tests.py`）を R7RS 互換の Proteus Scheme（`.scm`）へ移行した。

あわせて、[Makefile](../../../../Makefile) およびテストシェルから Scheme スクリプトを起動する標準パターン `RUN_PROTEUS_SCRIPT`（`bin/proteus` を優先し、未ビルド時は `RUN_SCHEME` / `gosh` へフォールバック）を確立し、移行完了後に旧 Python スクリプト 4 本を削除した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [docs/README.md](../../../README.md)
  - [docs/benchmarks/concurrency_evaluation.md](../../../benchmarks/concurrency_evaluation.md)
- 関連 Issue:
  - [Issue #795 (Synapse 並行性ベンチマーク・CI 回帰ゲート)](../0500-0999/795-restore-concurrency-dod-criteria-and-add-scaling-benchmark-and-ci-regression-gate.md)
  - [Issue #932 (C99 PEG 文法埋め込み・`proteus-cc` ドライバ)](../0500-0999/932-build-native-aot-proteus-cc-compiler-driver-binary.md)
  - [Issue #1050 (SysV AMD64 ABI ランダムクロスリンクテスト生成器)](1050-implement-sysv-amd64-abi-random-cross-link-test-generator.md)
  - [Issue #1051 (UB-free ランダム C99・EMI 差分テストハーネス)](1051-implement-lir-vm-driven-emi-and-csmith-differential-harness.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規作成（Proteus Scheme スクリプト）
- [x] [scripts/embed_c99_grammar.scm](../../../../scripts/embed_c99_grammar.scm)
- [x] [scripts/verify_concurrency_regression.scm](../../../../scripts/verify_concurrency_regression.scm)
- [x] [scripts/gen_ubfree_c99.scm](../../../../scripts/gen_ubfree_c99.scm)
- [x] [scripts/gen_sysv_abi_tests.scm](../../../../scripts/gen_sysv_abi_tests.scm)

### 置換・削除済み（旧 Python スクリプト）
- [x] `scripts/embed_c99_grammar.py`（削除）
- [x] `scripts/verify_concurrency_regression.py`（削除）
- [x] `scripts/gen_ubfree_c99.py`（削除）
- [x] `scripts/gen_sysv_abi_tests.py`（削除）

### ビルド・テスト・ドキュメント更新対象
- [x] [Makefile](../../../../Makefile)
- [x] [mk/build.mk](../../../../mk/build.mk)
- [x] [mk/bench.mk](../../../../mk/bench.mk)
- [x] [mk/test_c99.mk](../../../../mk/test_c99.mk)
- [x] [mk/test_suites.mk](../../../../mk/test_suites.mk)
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [tests/c99/test_csmith_emi_diff.sh](../../../../tests/c99/test_csmith_emi_diff.sh)
- [x] [tests/c99/test_sysv_abi_fuzz.sh](../../../../tests/c99/test_sysv_abi_fuzz.sh)
- [x] [docs/benchmarks/concurrency_evaluation.md](../../../benchmarks/concurrency_evaluation.md)
- [x] [.agents/agents/it-specialist-information-retrieval.agent.md](../../../../.agents/agents/it-specialist-information-retrieval.agent.md)

### 参照ライブラリ
- [lib/core/json.scm](../../../../lib/core/json.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1106-migrate-tier1-codegen-and-verifier-scripts-to-scheme`

### 4.1 セキュリティ・脅威分析と対策
- **CWE-22（パストラバーサル）**: 全スクリプトに `safe-path?` を実装し、空文字・NUL バイト・`..` パス要素を拒否。
- **CWE-78（コマンドインジェクション）**: シェル呼び出しを一切行わず、出力ディレクトリ作成は呼び出し元（`Makefile` / テストシェル）の `mkdir -p` に限定。
- **CWE-400（リソース枯渇 / DoS）**: 入力読込上限（5 MiB = 5,242,880 文字）および `--count` 上限（1..10,000）を強制。
- **CWE-20（不正入力検証）**: 数値フラグ・必須フラグ・未知オプションの厳格検証を実施。

### 4.2 共通実行基盤（`RUN_PROTEUS_SCRIPT` ＆ R7RS 互換規約）
- [Makefile](../../../../Makefile) に `RUN_PROTEUS_SCRIPT`（`./bin/proteus` 優先、未ビルド時 `$(RUN_SCHEME)` フォールバック）を追加。
- [tests/c99/test_csmith_emi_diff.sh](../../../../tests/c99/test_csmith_emi_diff.sh) と [tests/c99/test_sysv_abi_fuzz.sh](../../../../tests/c99/test_sysv_abi_fuzz.sh) に `run_scheme_script` ヘルパを導入。
- `bin/proteus` と `gosh` の双方で同一動作するよう、`(cdr (command-line))`・`open-input-string`・Schrage Park–Miller 31-bit fixnum PRNG・ストリーム行出力を採用。

### 4.3 移行実装一覧
1. [scripts/embed_c99_grammar.scm](../../../../scripts/embed_c99_grammar.scm) ＆ [mk/build.mk](../../../../mk/build.mk) 更新（内容一致時 `mtime` 保持）
2. [scripts/verify_concurrency_regression.scm](../../../../scripts/verify_concurrency_regression.scm)（`-l lib/core/json.scm` 利用）＆ [mk/bench.mk](../../../../mk/bench.mk)・[concurrency_evaluation.md](../../../benchmarks/concurrency_evaluation.md) 更新
3. [scripts/gen_ubfree_c99.scm](../../../../scripts/gen_ubfree_c99.scm) ＆ [test_csmith_emi_diff.sh](../../../../tests/c99/test_csmith_emi_diff.sh)・[mk/test_c99.mk](../../../../mk/test_c99.mk) 更新
4. [scripts/gen_sysv_abi_tests.scm](../../../../scripts/gen_sysv_abi_tests.scm) ＆ [test_sysv_abi_fuzz.sh](../../../../tests/c99/test_sysv_abi_fuzz.sh)・[mk/test_c99.mk](../../../../mk/test_c99.mk)・[mk/test_suites.mk](../../../../mk/test_suites.mk) 更新
5. [mk/test_compiler.mk](../../../../mk/test_compiler.mk) の `lint_sexpr` 対象へ 4 スクリプトを登録し、旧 Python スクリプト 4 本を削除

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] 新規 4 スクリプト（`embed_c99_grammar.scm`, `verify_concurrency_regression.scm`, `gen_ubfree_c99.scm`, `gen_sysv_abi_tests.scm`）が `./bin/proteus` および `gosh` の双方で正常実行できること
- [x] `scripts/embed_c99_grammar.scm` が生成する `build/c99_grammar_embedded.scm` の `(c99-register-embedded-grammar! ...)` 文字列が旧 Python 版と完全一致し、内容一致時にファイルを書き換えないこと（冪等性確認）
- [x] `scripts/verify_concurrency_regression.scm` が正常（exit 0）・回帰検出（exit 1）・入力エラー/欠損（exit 2）の各ケースを正しく判定すること
- [x] `make test_emi_csmith_diff` が全ケース（60/60 EMI + 40/40 `gcc -O2` 一致・8 EMI ツイン）PASS すること
- [x] `make test_sysv_abi_fuzz` が全ケース（6/6 マトリクス × 48 双方向クロスリンクケース）PASS すること
- [x] 旧 Python スクリプト 4 本が削除され、`Makefile` / `mk/` / `tests/` / `docs/`（closed issue を除く）に残留参照がないこと
- [x] 必須品質ゲートがすべて PASS すること:
  - `make verify_zero_gauche` (PASS)
  - `make lint_sexpr` (393 files balanced) & `make test_lint_sexpr` (23/23 OK)
  - `make test_r7rs_traceability` (100% PASS)
  - `bash .githooks/pre-commit` (PASS)
  - `./bootstrap.sh`（14 モジュール・`proteus_stdlib`・最終 ELF `stage2 == stage3` ビット完全一致）
  - `make test_fast`（Tier 1–3 全 PASS）
