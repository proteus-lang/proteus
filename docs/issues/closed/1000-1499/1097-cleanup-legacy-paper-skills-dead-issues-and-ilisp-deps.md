---
ID: 1097
種別: Refactoring
優先度: Medium
ステータス: Closed
完了日: 2026-12-13
---

# [REFACTOR] 旧論文基盤スキル・リンク切れ台帳・`outputs/` 参照・`ilisp` 必須依存の全面整理 (ID: 1097)

## 1. 概要 / Summary
リポジトリ内の残存 audit 結果に基づき、旧 arXiv/OKF 論文基盤由来スキル 4 件の Proteus 向け刷新、未関係レポート `docs/benchmarks/sota_evaluation.md` の削除、`docs/issues/README.md` のリンク切れ解消・旧台帳整理、設計書内 `outputs/` パス修正、および `ilisp` に直接依存していた 4 スクリプトの Gauche / Proteus ネイティブ移行を完了した。

---

## 2. 実施内容 / Implemented Changes
1. **`.agents/skills/` 旧スキル 4 件の Proteus 向け刷新**:
   - `verify-quality-gates/SKILL.md`, `refine-existing-feature/SKILL.md`, `strategic-innovation-hearing/SKILL.md`, `strategic-innovation-planning/SKILL.md` を Proteus の 16 大専門エージェント体制・5 大品質ゲート構成へ全面改訂。
2. **不要ベンチマークレポート削除**:
   - `docs/benchmarks/sota_evaluation.md`（旧 Pure Python BM25/HNSW 検索評価レポート）を削除。
3. **`docs/issues/README.md` 整理**:
   - ファイル名不一致の 6 件（`1082`, `1063`, `1028`, `1027`, `520`, `511`）のリンクを実ファイル名へ修正し、`1082` を完了台帳へ移動。
   - 未移植の旧論文基盤 Issue 行 345 件を削除し、712 件のリンク中リンク切れ 0 件を達成。
4. **設計書内 `outputs/` 参照修正**:
   - `DSN-33-41` および `DSN-33-43` の `outputs/` 参照を `benchmarks/baselines/` / `build/benchmarks/` / `benchmarks/` へ更新。
5. **`ilisp` 必須依存 4 ファイルの移行**:
   - `tests/lir/test_fuzz_lir.sh`: Gauche (`gosh`) デフォルト実行へ移行（`make test_fuzz_lir` 62/62 PASS）。
   - `tests/c99/test_c_ddc_determinism.sh`: Tier 1 を `gosh` vs ネイティブセルフホスト `bin/proteus-cc` 比較へ移行（`bash -n` PASS）。
   - `tools/differential_test_proteus.py`: `ilisp` 撤廃・`Proteus-AOT`/`Proteus`/`Proteus-VM` 修正・`chibi-scheme -q` 対応・出力先 `build/benchmarks/` 化（6 処理系 × 5 ワークロード 100% 一致 PASS）。
   - `benchmarks/benchmark_proteus.py`: `ilisp` を `Ref-Interp`（`gosh`/`chibi-scheme`/`bin/proteus-vm` 自動検出）へ置換・AOT/JIT 実行修正（`fib_loop` 正常完走・AOT `31.0x` / JIT `3.7x`）。

---

## 3. 検証結果 / Verification Results
- `python3 -m py_compile` (対象 5 ファイル): PASS
- `make test_verify_regression`: 6/6 PASS
- `make test_fuzz_lir`: 62/62 PASS (x86-64 vs C99 100% 一致)
- `python3 tools/differential_test_proteus.py --workloads fib_loop,fact_loop,sum_loop,poly_loop,tri_loop`: PASS（全 6 処理系完全一致）
- `python3 benchmarks/benchmark_proteus.py --iterations 2 --workloads fib_loop`: PASS
- `bash -n tests/c99/test_c_ddc_determinism.sh`: PASS
- `docs/issues/README.md` リンク検証: 712 件中リンク切れ 0 件
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability` ＆ `bash .githooks/pre-commit`: PASS
