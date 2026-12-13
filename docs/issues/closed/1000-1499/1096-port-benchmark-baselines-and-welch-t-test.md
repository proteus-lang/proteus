---
ID: 1096
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-13
---

# [FEAT/ENH] 並行性比較ベンチ・正典ベンチ基準データの移植、Welch's t-test 統計回帰検定統合、および DSN-25 リンク修正 (ID: 1096)

## 1. 概要 / Summary
`/workspace/arxiv-security-papers` から Proteus 側で不足・リンク切れとなっていたベンチマーク資産を移植し、ゼロ外部依存の Welch's t-test 統計回帰検定を `benchmarks/verify_regression.py` および `benchmarks/benchmark_proteus.py` に統合した。あわせて `DSN-33-22` 内の未移植設計書 `DSN-25` へのリンク切れをテキスト参照に修正した。

---

## 2. 実施内容 / Implemented Changes
1. **並行性ベンチマーク他言語比較コード移植 (`benchmarks/baseline_comparisons/`)**:
   - `bench_go.go`, `bench_erlang.erl`, `rust_bench/{Cargo.toml,Cargo.lock,src/main.rs}` のソース 5 ファイルを移植（`*.beam` / `rust_bench/target/` は `.gitignore` へ追加）。
   - `docs/benchmarks/concurrency_evaluation.md` からの相対リンク切れを解消。
2. **ベンチマーク基準データ移植 (`benchmarks/baselines/`) ＆ パス修正**:
   - `canonical_baseline.json` / `latest.json` を `benchmarks/baselines/` へ移植（旧キー `ulisp_c` / `ratio_x86_to_ulisp_c` を現行スキーマ `proteus_c` / `ratio_x86_to_proteus_c` へ正規化）。
   - `benchmarks/verify_regression.py`・`benchmarks/benchmark_c_vs_x86.py` の `ROOT_DIR` バグ（1 階層上参照）および `outputs/benchmarks/` 参照を排除。
   - `benchmarks/benchmark_c_vs_x86.py` の `measure_execution()` に `iterations` / `raw_samples_ms` 出力を追加。
   - `mk/bench.mk`（`bench_ci` 参照先修正、`test_verify_regression` 追加）および `benchmarks/README.md` を更新。
3. **`DSN-33-22` の `DSN-25` リンク切れ修正**:
   - `docs/designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md` の `DSN-25-pure_python_packrat_peg_parser_engine.md` リンク（2 箇所）をテキスト参照へ修正。
4. **Welch's t-test 統計回帰検定の統合**:
   - `benchmarks/stats_regression.py` を新設（Lentz 連分数不完全ベータ関数、Student's t 上側確率、Welch's t-test、CWE-22/369/400 防御）。
   - `benchmarks/verify_regression.py`・`benchmarks/benchmark_proteus.py` へ統計回帰検定を統合（`--p-value`, `--strict`, `--no-stats`, `--json-out` 等対応）。
   - 単体・結合テスト `tests/compiler/test_verify_regression.py` を追加。

---

## 3. 検証結果 / Verification Results
- `python3 -m py_compile` (5 ファイル): PASS
- `make test_verify_regression`: 6/6 PASS (`0.008s`)
- `python3 benchmarks/verify_regression.py --json-out build/regression_report.json`: PASS（全 6 ワークロードで Welch `t` / `p` 値付き検証完了）
- `docs/benchmarks/concurrency_evaluation.md` リンク検証: 全解決・`docs/designs/` 内 `DSN-25*.md` 残存 0 件
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability` ＆ `bash .githooks/pre-commit`: PASS
